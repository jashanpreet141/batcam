import AVFoundation
import Combine
import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Owns the capture session and all manual camera state for batcam.
///
/// Phase 0/1 scope: tele-first lens selection, manual exposure, manual focus,
/// manual white balance, digital zoom, DNG RAW / HEIC / RAW+JPEG stills, and
/// the on-device capability probe.
final class CameraController: NSObject, ObservableObject {

    // MARK: Session

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.jashanpreet141.batcam.session", qos: .userInitiated)
    private let saveQueue = DispatchQueue(label: "com.jashanpreet141.batcam.save", qos: .userInitiated)

    private var activeDevice: AVCaptureDevice?
    private var activeInput: AVCaptureDeviceInput?
    private var configured = false
    private var rawPixelFormatCache: OSType?
    private var heicAvailableCache = false
    private var captureDelegates: [Int64: PhotoCaptureDelegate] = [:]
    private var meterTimer: Timer?
    private var currentVideoOrientation: AVCaptureVideoOrientation = .landscapeRight
    private let photosQueue = DispatchQueue(label: "com.jashanpreet141.batcam.photos", qos: .utility)
    private var lensRequestID = 0

    // MARK: Published UI state

    @Published var lensOptions: [LensOption] = []
    @Published var selectedLensKind: LensKind = .tele
    @Published var isStarting = true
    @Published var isSessionRunning = false
    @Published var permissionDenied = false
    @Published var errorMessage: String?
    @Published var toast: String?
    @Published var interruptionMessage: String?

    // Exposure
    @Published var exposureMode: ExposureModeOption = .auto
    @Published var isoRange: ClosedRange<Float> = 24...2000
    @Published var shutterRange: ClosedRange<Double> = (1.0 / 8000.0)...1.0
    @Published var iso: Float = 100
    @Published var shutterSeconds: Double = 1.0 / 60.0
    @Published var evBias: Float = 0
    @Published var displayISO: Float = 100
    @Published var displayShutter: Double = 1.0 / 60.0

    // Focus
    @Published var focusMode: FocusModeOption = .auto
    @Published var focusSlider: Double = 0.5
    @Published var displayFocus: Double = 0.5

    // White balance
    @Published var whiteBalanceMode: WhiteBalanceModeOption = .auto
    @Published var kelvin: Double = 5200
    @Published var tint: Double = 0

    // Lens / zoom
    @Published var zoom: Double = 1.0
    @Published var maxZoom: Double = 1.0
    @Published var lensAperture: Double = 2.4

    // Still capture
    @Published var rawAvailable = false
    @Published var heicAvailable = false
    @Published var photoFormat: PhotoFormatOption = .heic
    @Published var isCapturing = false

    // Capability probe
    @Published var isProbing = false
    @Published var probeReport: CapabilityReport?
    @Published var probeReportURL: URL?

    let evBiasLimit: Float = 3.0

    var availablePhotoFormats: [PhotoFormatOption] {
        var formats: [PhotoFormatOption] = []
        if rawAvailable {
            formats.append(.raw)
            formats.append(.rawPlusJpeg)
        }
        if heicAvailable || !rawAvailable {
            formats.append(.heic)
        }
        if formats.isEmpty {
            formats = [.heic]
        }
        return formats
    }

    /// Bayer RAW capture requires the device video zoom factor to be 1.0.
    var rawFormatSelected: Bool { photoFormat == .raw || photoFormat == .rawPlusJpeg }

    var probeJSONString: String {
        guard let report = probeReport else { return "" }
        return CapabilityProbe.encodeToString(report)
    }

    // MARK: Lifecycle

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(sessionInterrupted(_:)),
            name: .AVCaptureSessionWasInterrupted,
            object: session
        )
        center.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded(_:)),
            name: .AVCaptureSessionInterruptionEnded,
            object: session
        )
        center.addObserver(
            self,
            selector: #selector(sessionRuntimeError(_:)),
            name: .AVCaptureSessionRuntimeError,
            object: session
        )
    }

    deinit {
        meterTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permissionDenied = false
            sessionQueue.async { [weak self] in self?.startOnQueue() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        self.permissionDenied = false
                        self.sessionQueue.async { self.startOnQueue() }
                    } else {
                        self.permissionDenied = true
                        self.isStarting = false
                        self.isSessionRunning = false
                    }
                }
            }
        case .denied, .restricted:
            permissionDenied = true
            isStarting = false
            isSessionRunning = false
        @unknown default:
            permissionDenied = true
            isStarting = false
        }
    }

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
                start()
            }
        case .background:
            sessionQueue.async { [weak self] in
                guard let self else { return }
                if self.session.isRunning {
                    self.session.stopRunning()
                }
                DispatchQueue.main.async {
                    self.isSessionRunning = false
                }
            }
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    func restartSession() {
        sessionQueue.async { [weak self] in
            guard let self, self.configured else { return }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            let running = self.session.isRunning
            DispatchQueue.main.async {
                self.isSessionRunning = running
                self.isStarting = false
                if running {
                    self.interruptionMessage = nil
                    self.errorMessage = nil
                } else {
                    self.errorMessage = "The camera could not start. Close any other camera app, then try again."
                }
            }
        }
    }

    func retrySetup() {
        errorMessage = nil
        isStarting = true
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            self.session.beginConfiguration()
            for input in self.session.inputs {
                self.session.removeInput(input)
            }
            for output in self.session.outputs {
                self.session.removeOutput(output)
            }
            self.session.commitConfiguration()
            self.activeInput = nil
            self.activeDevice = nil
            self.configured = false
            self.startOnQueue()
        }
    }

    // MARK: Setup (sessionQueue)

    private func startOnQueue() {
        if !configured {
            configureOnQueue()
        }
        guard configured else {
            DispatchQueue.main.async {
                self.isStarting = false
                self.isSessionRunning = false
            }
            return
        }
        if !session.isRunning {
            session.startRunning()
        }
        let running = session.isRunning
        DispatchQueue.main.async {
            self.isSessionRunning = running
            self.isStarting = false
            if running {
                self.errorMessage = nil
                self.interruptionMessage = nil
                self.startMeterTimerIfNeeded()
            } else {
                self.errorMessage = "The camera could not start. Close any other camera app, then try again."
            }
        }
        refreshPhotoCapabilitiesOnQueue()
        sessionQueue.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshPhotoCapabilitiesOnQueue()
        }
    }

    private func configureOnQueue() {
        let options = makeLensOptions()
        guard let chosen = options.first(where: { $0.kind == .tele })
            ?? options.first(where: { $0.kind == .wide })
            ?? options.first
        else {
            failSetup("No camera is available on this device.")
            return
        }

        session.beginConfiguration()
        session.sessionPreset = .photo

        guard session.canAddOutput(photoOutput) else {
            session.commitConfiguration()
            failSetup("Could not add the photo output.")
            return
        }
        session.addOutput(photoOutput)
        photoOutput.maxPhotoQualityPrioritization = .quality

        do {
            let input = try AVCaptureDeviceInput(device: chosen.device)
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                failSetup("Could not add the camera input.")
                return
            }
            session.addInput(input)
            activeInput = input
            activeDevice = chosen.device
            session.commitConfiguration()
        } catch {
            session.commitConfiguration()
            failSetup("Could not open the camera: \(error.localizedDescription)")
            return
        }

        configured = true

        let format = chosen.device.activeFormat
        let iRange = format.minISO...max(format.minISO, format.maxISO)
        let minShutter = min(format.minExposureDuration.seconds, format.maxExposureDuration.seconds)
        let maxShutter = max(format.minExposureDuration.seconds, format.maxExposureDuration.seconds)
        let sRange = max(minShutter, 0.000001)...max(maxShutter, 0.000001)
        let initISO = Float(100).batClamped(to: iRange)
        let initShutter = (1.0 / 60.0).batClamped(to: sRange)
        let maxZoomValue = max(1.0, Double(chosen.device.maxAvailableVideoZoomFactor))
        let lensPosition = Double(chosen.device.lensPosition).batClamped(to: 0...1)

        DispatchQueue.main.async {
            self.lensOptions = options
            self.selectedLensKind = chosen.kind
            self.lensAperture = chosen.aperture
            self.isoRange = iRange
            self.shutterRange = sRange
            self.maxZoom = maxZoomValue
            self.iso = initISO
            self.shutterSeconds = initShutter
            self.evBias = 0
            self.displayISO = initISO
            self.displayShutter = initShutter
            self.focusSlider = lensPosition
            self.displayFocus = lensPosition
            self.zoom = 1.0
            self.exposureMode = .auto
            self.focusMode = .auto
            self.whiteBalanceMode = .auto
            self.errorMessage = nil
            self.permissionDenied = false
        }

        applyDeviceDefaultsOnQueue(chosen.device)
    }

    private func failSetup(_ message: String) {
        configured = false
        DispatchQueue.main.async {
            self.errorMessage = message
            self.isStarting = false
            self.isSessionRunning = false
        }
    }

    private func makeLensOptions() -> [LensOption] {
        var options: [LensOption] = []

        if let tele = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) {
            options.append(
                LensOption(
                    id: tele.uniqueID,
                    kind: .tele,
                    title: LensKind.tele.title,
                    focalHint: LensKind.tele.focalHint,
                    aperture: Double(tele.lensAperture),
                    device: tele
                )
            )
        }
        if let wide = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
            options.append(
                LensOption(
                    id: wide.uniqueID,
                    kind: .wide,
                    title: LensKind.wide.title,
                    focalHint: LensKind.wide.focalHint,
                    aperture: Double(wide.lensAperture),
                    device: wide
                )
            )
        }
        if let front = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front)
        {
            options.append(
                LensOption(
                    id: front.uniqueID,
                    kind: .front,
                    title: LensKind.front.title,
                    focalHint: LensKind.front.focalHint,
                    aperture: Double(front.lensAperture),
                    device: front
                )
            )
        }
        return options
    }

    private func applyDeviceDefaultsOnQueue(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }

        if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
            let low = device.minExposureTargetBias
            let high = max(low, device.maxExposureTargetBias)
            device.setExposureTargetBias(Float(0).batClamped(to: low...high), completionHandler: nil)
        }

        if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        } else if device.isFocusModeSupported(.autoFocus) {
            device.focusMode = .autoFocus
        }

        if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            device.whiteBalanceMode = .continuousAutoWhiteBalance
        }

        let maxZ = max(1.0, device.maxAvailableVideoZoomFactor)
        let minZ = max(1.0, min(device.minAvailableVideoZoomFactor, maxZ))
        if minZ <= maxZ {
            device.videoZoomFactor = CGFloat(1.0).batClamped(to: minZ...maxZ)
        }
    }

    // MARK: Device configuration (sessionQueue)

    private func applyExposureOnQueue(manual: Bool, iso: Float, shutter: Double, bias: Float) {
        guard let device = activeDevice, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }

        if manual, device.isExposureModeSupported(.custom) {
            let format = device.activeFormat
            let clampedISO = iso.batClamped(to: format.minISO...max(format.minISO, format.maxISO))
            var duration = CMTime(seconds: max(shutter, 0.000001), preferredTimescale: 1_000_000_000)
            duration = CMTimeMaximum(format.minExposureDuration, CMTimeMinimum(format.maxExposureDuration, duration))
            device.setExposureModeCustom(duration: duration, iso: clampedISO, completionHandler: nil)
        } else if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
            let low = device.minExposureTargetBias
            let high = max(low, device.maxExposureTargetBias)
            device.setExposureTargetBias(bias.batClamped(to: low...high), completionHandler: nil)
        }
    }

    private func applyFocusOnQueue(manual: Bool, position: Float) {
        guard let device = activeDevice, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }

        if manual, device.isLockingFocusWithCustomLensPositionSupported {
            device.setFocusModeLocked(lensPosition: position.batClamped(to: 0...1), completionHandler: nil)
        } else if device.isFocusModeSupported(.autoFocus) {
            device.focusMode = .autoFocus
        } else if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }
    }

    private func applyTapFocusOnQueue(x: CGFloat, y: CGFloat) {
        guard let device = activeDevice else { return }
        guard device.isFocusPointOfInterestSupported, (try? device.lockForConfiguration()) != nil else {
            applyFocusOnQueue(manual: false, position: 0)
            return
        }
        defer { device.unlockForConfiguration() }
        device.focusPointOfInterest = CGPoint(x: x.batClamped(to: 0...1), y: y.batClamped(to: 0...1))
        if device.isFocusModeSupported(.autoFocus) {
            device.focusMode = .autoFocus
        } else if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }
    }

    private func applyWhiteBalanceOnQueue(manual: Bool, kelvin: Double, tint: Double) {
        guard let device = activeDevice, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }

        if manual, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                temperature: Float(kelvin),
                tint: Float(tint)
            )
            var gains = device.deviceWhiteBalanceGains(for: values)
            let maxGain = device.maxWhiteBalanceGain
            let lower: Float = min(1.0, maxGain)
            let upper: Float = max(lower, maxGain)
            gains.redGain = gains.redGain.batClamped(to: lower...upper)
            gains.greenGain = gains.greenGain.batClamped(to: lower...upper)
            gains.blueGain = gains.blueGain.batClamped(to: lower...upper)
            device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            device.whiteBalanceMode = .continuousAutoWhiteBalance
        }
    }

    private func applyZoomOnQueue(_ factor: CGFloat) {
        guard let device = activeDevice, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }

        let maxZ = max(1.0, device.maxAvailableVideoZoomFactor)
        let minZ = max(1.0, min(device.minAvailableVideoZoomFactor, maxZ))
        let target = factor.batClamped(to: min(minZ, maxZ)...maxZ)
        device.videoZoomFactor = target
    }

    private func reapplyAllModes() {
        let expManual = exposureMode == .manual
        let isoValue = iso
        let shutterValue = shutterSeconds
        let biasValue = evBias
        let focusManual = focusMode == .manual
        let focusPosition = Float(focusSlider)
        let wbManual = whiteBalanceMode == .manual
        let kelvinValue = kelvin
        let tintValue = tint
        let zoomValue = zoom

        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.applyExposureOnQueue(manual: expManual, iso: isoValue, shutter: shutterValue, bias: biasValue)
            self.applyFocusOnQueue(manual: focusManual, position: focusPosition)
            self.applyWhiteBalanceOnQueue(manual: wbManual, kelvin: kelvinValue, tint: tintValue)
            self.applyZoomOnQueue(CGFloat(zoomValue))
        }
    }

    // MARK: Lens selection (main -> sessionQueue)

    func selectLens(_ kind: LensKind) {
        guard kind != selectedLensKind else { return }
        guard let option = lensOptions.first(where: { $0.kind == kind }) else { return }
        let oldKind = selectedLensKind
        selectedLensKind = kind
        lensAperture = option.aperture
        lensRequestID &+= 1
        let requestID = lensRequestID
        sessionQueue.async { [weak self] in
            self?.switchLensOnQueue(option: option, oldKind: oldKind, requestID: requestID)
        }
    }

    private func switchLensOnQueue(option: LensOption, oldKind: LensKind, requestID: Int) {
        let oldInput = activeInput
        guard let newInput = try? AVCaptureDeviceInput(device: option.device) else {
            DispatchQueue.main.async {
                guard self.lensRequestID == requestID else { return }
                self.selectedLensKind = oldKind
                if let old = self.lensOptions.first(where: { $0.kind == oldKind }) {
                    self.lensAperture = old.aperture
                }
                self.showToast("Could not open \(option.title).")
            }
            return
        }

        session.beginConfiguration()
        if let oldInput {
            session.removeInput(oldInput)
        }
        guard session.canAddInput(newInput) else {
            if let oldInput, session.canAddInput(oldInput) {
                session.addInput(oldInput)
            }
            session.commitConfiguration()
            DispatchQueue.main.async {
                guard self.lensRequestID == requestID else { return }
                self.selectedLensKind = oldKind
                if let old = self.lensOptions.first(where: { $0.kind == oldKind }) {
                    self.lensAperture = old.aperture
                }
                self.showToast("Could not switch to \(option.title).")
            }
            return
        }

        session.addInput(newInput)
        activeInput = newInput
        activeDevice = option.device
        session.commitConfiguration()

        let device = option.device
        let format = device.activeFormat
        let iRange = format.minISO...max(format.minISO, format.maxISO)
        let minShutter = min(format.minExposureDuration.seconds, format.maxExposureDuration.seconds)
        let maxShutter = max(format.minExposureDuration.seconds, format.maxExposureDuration.seconds)
        let sRange = max(minShutter, 0.000001)...max(maxShutter, 0.000001)
        let maxZoomValue = max(1.0, Double(device.maxAvailableVideoZoomFactor))
        let lensPosition = Double(device.lensPosition).batClamped(to: 0...1)

        // Apply the latest hardware state even if a newer tap arrived meanwhile:
        // a newer failure rolls back on top of this, and a newer success overwrites it.
        DispatchQueue.main.async {
            self.selectedLensKind = option.kind
            self.lensAperture = option.aperture
            self.isoRange = iRange
            self.shutterRange = sRange
            self.maxZoom = maxZoomValue
            self.iso = self.iso.batClamped(to: iRange)
            self.shutterSeconds = self.shutterSeconds.batClamped(to: sRange)
            // Each physical lens has its own focus mechanism: start the new lens in AF.
            self.zoom = 1.0
            self.focusMode = .auto
            self.focusSlider = lensPosition
            self.displayFocus = lensPosition
            self.reapplyAllModes()
        }
        refreshPhotoCapabilitiesOnQueue()
        sessionQueue.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshPhotoCapabilitiesOnQueue()
        }
    }

    // MARK: Manual control setters (UI / main thread)

    func setExposureMode(_ mode: ExposureModeOption) {
        if mode == .manual {
            let newISO = displayISO.batClamped(to: isoRange)
            let newShutter = displayShutter.batClamped(to: shutterRange)
            iso = newISO
            shutterSeconds = newShutter
            exposureMode = mode
            let bias = evBias
            sessionQueue.async { [weak self] in
                self?.applyExposureOnQueue(manual: true, iso: newISO, shutter: newShutter, bias: bias)
            }
        } else {
            exposureMode = mode
            let currentISO = iso
            let currentShutter = shutterSeconds
            let bias = evBias
            sessionQueue.async { [weak self] in
                self?.applyExposureOnQueue(manual: false, iso: currentISO, shutter: currentShutter, bias: bias)
            }
        }
    }

    func setISO(_ value: Float) {
        let clamped = value.batClamped(to: isoRange)
        iso = clamped
        guard exposureMode == .manual else { return }
        let shutter = shutterSeconds
        let bias = evBias
        sessionQueue.async { [weak self] in
            self?.applyExposureOnQueue(manual: true, iso: clamped, shutter: shutter, bias: bias)
        }
    }

    func setShutterSeconds(_ value: Double) {
        let clamped = value.batClamped(to: shutterRange)
        shutterSeconds = clamped
        guard exposureMode == .manual else { return }
        let currentISO = iso
        let bias = evBias
        sessionQueue.async { [weak self] in
            self?.applyExposureOnQueue(manual: true, iso: currentISO, shutter: clamped, bias: bias)
        }
    }

    func setEVBias(_ value: Float) {
        let clamped = value.batClamped(to: -evBiasLimit...evBiasLimit)
        evBias = clamped
        guard exposureMode == .auto else { return }
        let currentISO = iso
        let currentShutter = shutterSeconds
        sessionQueue.async { [weak self] in
            self?.applyExposureOnQueue(manual: false, iso: currentISO, shutter: currentShutter, bias: clamped)
        }
    }

    func setFocusMode(_ mode: FocusModeOption) {
        focusMode = mode
        if mode == .manual {
            // Seed from the live lens position so switching AF -> MF does not jump focus.
            let fallback = Float(displayFocus.batClamped(to: 0...1))
            focusSlider = Double(fallback)
            sessionQueue.async { [weak self] in
                guard let self else { return }
                let devicePosition = self.activeDevice?.lensPosition ?? fallback
                let live = devicePosition.batClamped(to: 0...1)
                self.applyFocusOnQueue(manual: true, position: live)
                DispatchQueue.main.async {
                    guard self.focusMode == .manual else { return }
                    self.focusSlider = Double(live)
                    self.displayFocus = Double(live)
                }
            }
        } else {
            sessionQueue.async { [weak self] in
                self?.applyFocusOnQueue(manual: false, position: 0)
            }
        }
    }

    func setFocusPosition(_ value: Double) {
        let clamped = value.batClamped(to: 0...1)
        focusSlider = clamped
        guard focusMode == .manual else { return }
        sessionQueue.async { [weak self] in
            self?.applyFocusOnQueue(manual: true, position: Float(clamped))
        }
    }

    func refocus() {
        if focusMode == .manual {
            focusMode = .auto
        }
        sessionQueue.async { [weak self] in
            self?.applyFocusOnQueue(manual: false, position: 0)
        }
    }

    func focus(at devicePoint: CGPoint) {
        if focusMode == .manual {
            focusMode = .auto
        }
        let x = devicePoint.x
        let y = devicePoint.y
        sessionQueue.async { [weak self] in
            self?.applyTapFocusOnQueue(x: x, y: y)
        }
    }

    func setWhiteBalanceMode(_ mode: WhiteBalanceModeOption) {
        whiteBalanceMode = mode
        let kelvinValue = kelvin
        let tintValue = tint
        sessionQueue.async { [weak self] in
            self?.applyWhiteBalanceOnQueue(manual: mode == .manual, kelvin: kelvinValue, tint: tintValue)
        }
    }

    func setKelvin(_ value: Double) {
        let clamped = value.batClamped(to: 2000...10000)
        kelvin = clamped
        guard whiteBalanceMode == .manual else { return }
        let tintValue = tint
        sessionQueue.async { [weak self] in
            self?.applyWhiteBalanceOnQueue(manual: true, kelvin: clamped, tint: tintValue)
        }
    }

    func setTint(_ value: Double) {
        let clamped = value.batClamped(to: -150...150)
        tint = clamped
        guard whiteBalanceMode == .manual else { return }
        let kelvinValue = kelvin
        sessionQueue.async { [weak self] in
            self?.applyWhiteBalanceOnQueue(manual: true, kelvin: kelvinValue, tint: clamped)
        }
    }

    func setZoom(_ value: Double) {
        let upper = max(1.0, maxZoom)
        var clamped = value.batClamped(to: 1.0...upper)
        // Bayer RAW is only legal at exactly 1.0x zoom on the capture device.
        if rawFormatSelected {
            clamped = 1.0
        }
        zoom = clamped
        sessionQueue.async { [weak self] in
            self?.applyZoomOnQueue(CGFloat(clamped))
        }
    }

    func setPhotoFormat(_ format: PhotoFormatOption) {
        guard availablePhotoFormats.contains(format) else { return }
        photoFormat = format
        if (format == .raw || format == .rawPlusJpeg), zoom > 1.0 {
            setZoom(1.0)
            showToast("RAW captures at 1.0× zoom — zoom reset.")
        }
    }

    func updateVideoOrientation(_ orientation: AVCaptureVideoOrientation) {
        currentVideoOrientation = orientation
    }

    // MARK: Metering

    private func startMeterTimerIfNeeded() {
        guard meterTimer == nil else { return }
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.pollDeviceState()
        }
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
    }

    private func pollDeviceState() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            let liveISO = device.iso
            let liveShutter = device.exposureDuration.seconds
            let liveFocus = Double(device.lensPosition)
            guard liveISO.isFinite, liveShutter.isFinite, liveFocus.isFinite else { return }
            DispatchQueue.main.async {
                self.displayISO = liveISO
                self.displayShutter = liveShutter
                self.displayFocus = liveFocus
            }
        }
    }

    // MARK: Photo capture

    func capturePhoto() {
        guard !isCapturing else { return }
        guard isSessionRunning else {
            showToast("Camera is not running.")
            return
        }
        isCapturing = true
        let format = photoFormat
        let orientation = currentVideoOrientation
        // In photo mode, .quality/.balanced can override manual exposure values.
        // Use .speed whenever exposure is manually locked so the captured frame
        // actually uses the ISO and shutter shown in the HUD.
        let preserveManual = exposureMode == .manual || focusMode == .manual || whiteBalanceMode == .manual
        sessionQueue.async { [weak self] in
            self?.capturePhotoOnQueue(
                format: format,
                orientation: orientation,
                preserveManual: preserveManual
            )
        }
    }

    private func rawPixelFormat() -> OSType? {
        photoOutput.availableRawPhotoPixelFormatTypes.first {
            AVCapturePhotoOutput.isBayerRAWPixelFormat($0)
        }
    }

    /// Only trust a RAW pixel format the photo output currently advertises.
    private func validatedRawPixelFormat() -> OSType? {
        let available = photoOutput.availableRawPhotoPixelFormatTypes
        if let cached = rawPixelFormatCache, available.contains(cached) {
            return cached
        }
        return rawPixelFormat()
    }

    private func refreshPhotoCapabilitiesOnQueue() {
        let rawFormat = rawPixelFormat()
        rawPixelFormatCache = rawFormat
        heicAvailableCache = photoOutput.availablePhotoCodecTypes.contains(.hevc)
        let raw = rawFormat != nil
        let heic = heicAvailableCache
        DispatchQueue.main.async {
            self.rawAvailable = raw
            self.heicAvailable = heic
            if !self.availablePhotoFormats.contains(self.photoFormat) {
                self.photoFormat = raw ? .rawPlusJpeg : .heic
            }
        }
    }

    private func failCaptureOnQueue(_ message: String) {
        DispatchQueue.main.async {
            self.isCapturing = false
            self.showToast(message)
        }
    }

    private func capturePhotoOnQueue(
        format: PhotoFormatOption,
        orientation: AVCaptureVideoOrientation,
        preserveManual: Bool
    ) {
        guard session.isRunning else {
            failCaptureOnQueue("Camera is not running.")
            return
        }

        let rawType = validatedRawPixelFormat()

        if format == .raw && rawType == nil {
            failCaptureOnQueue("RAW capture is not available on this lens.")
            return
        }
        if format == .rawPlusJpeg && rawType == nil {
            failCaptureOnQueue("RAW is not available on this lens. Pick HEIC or switch lenses.")
            return
        }

        let requestsRaw = rawType != nil && (format == .raw || format == .rawPlusJpeg)
        if requestsRaw, let device = activeDevice, abs(device.videoZoomFactor - 1.0) > 0.01 {
            // AVCapturePhotoOutput raises NSInvalidArgumentException for Bayer RAW at zoom != 1.0.
            failCaptureOnQueue("RAW needs 1.0× zoom. Zoom out or switch to HEIC.")
            return
        }

        let wantsRaw: Bool
        let wantsProcessed: Bool
        let processedExt: String
        let settings: AVCapturePhotoSettings

        if format == .raw, let rawType {
            settings = AVCapturePhotoSettings(rawPixelFormatType: rawType)
            wantsRaw = true
            wantsProcessed = false
            processedExt = "dng"
        } else if format == .rawPlusJpeg, let rawType {
            settings = AVCapturePhotoSettings(
                rawPixelFormatType: rawType,
                processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg]
            )
            wantsRaw = true
            wantsProcessed = true
            processedExt = "jpg"
        } else {
            // HEIC when the hardware encoder reports HEVC, otherwise JPEG.
            let useHEIC = heicAvailableCache
            settings = AVCapturePhotoSettings(
                format: [AVVideoCodecKey: useHEIC ? AVVideoCodecType.hevc : AVVideoCodecType.jpeg]
            )
            wantsRaw = false
            wantsProcessed = true
            processedExt = useHEIC ? "heic" : "jpg"
        }

        settings.flashMode = .off
        // Bayer RAW requires .speed, and manual locks are only honored at .speed.
        settings.photoQualityPrioritization = (requestsRaw || preserveManual) ? .speed : .quality

        if let connection = photoOutput.connection(with: .video), connection.isVideoOrientationSupported {
            connection.videoOrientation = orientation
        }

        let settingsID = settings.uniqueID
        let delegate = PhotoCaptureDelegate(
            expectsRaw: wantsRaw,
            expectsProcessed: wantsProcessed,
            processedExtension: processedExt
        ) { [weak self] result in
            self?.photoCaptureFinished(result, settingsID: settingsID)
        }
        captureDelegates[settingsID] = delegate
        photoOutput.capturePhoto(with: settings, delegate: delegate)
    }

    private func photoCaptureFinished(_ result: PhotoCaptureResult, settingsID: Int64) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.captureDelegates.removeValue(forKey: settingsID)

            guard !result.files.isEmpty else {
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.showToast("Capture failed: \(result.error ?? "no image data")")
                }
                return
            }

            self.saveQueue.async { [weak self] in
                guard let self else { return }
                let outcome = self.writeCaptureToFiles(result: result)
                DispatchQueue.main.async {
                    self.isCapturing = false
                    if let message = outcome.message {
                        self.showToast(message)
                    } else {
                        self.showToast("Capture failed: \(outcome.error ?? "could not save")")
                    }
                }
                guard let names = outcome.names, !names.isEmpty else { return }
                let files = result.files
                // Photos runs on its own queue so the shutter is never blocked by
                // the permission prompt or by library processing.
                self.photosQueue.async { [weak self] in
                    self?.saveCaptureToPhotos(files: files, names: names)
                }
            }
        }
    }

    // MARK: Saving

    private func writeCaptureToFiles(
        result: PhotoCaptureResult
    ) -> (message: String?, error: String?, names: [String]?) {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return (nil, "Documents folder is unavailable.", nil)
        }
        let shotsDirectory = docs.appendingPathComponent("Shots", isDirectory: true)

        do {
            try fm.createDirectory(at: shotsDirectory, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
            let stamp = formatter.string(from: Date())

            var names: [String] = []
            for file in result.files {
                let name = "BAT_\(stamp)_\(file.label).\(file.fileExtension)"
                let url = shotsDirectory.appendingPathComponent(name)
                try file.data.write(to: url, options: [.atomic])
                names.append(name)
            }

            let labels = result.files.map(\.label).joined(separator: "+")
            var message = "Saved \(labels) → Files"
            if let captureError = result.error {
                message += " · \(captureError)"
            }
            return (message, nil, names)
        } catch {
            return (nil, error.localizedDescription, nil)
        }
    }

    /// Saves the capture to Photos off the capture path. RAW+JPEG pairs are added
    /// to one asset (JPEG as `.photo`, DNG as `.alternatePhoto`).
    private func saveCaptureToPhotos(files: [CapturedFile], names: [String]) {
        let authSemaphore = DispatchSemaphore(value: 0)
        let authBox = BatBox<PHAuthorizationStatus>(.notDetermined)
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            authBox.set(status)
            authSemaphore.signal()
        }
        if authSemaphore.wait(timeout: .now() + 300) == .timedOut {
            toastFromPhotos("Files ✓ · Photos: permission prompt unanswered")
            return
        }
        let authStatus = authBox.get()
        guard authStatus == .authorized || authStatus == .limited else {
            toastFromPhotos("Files ✓ · Photos: access denied")
            return
        }

        let saveSemaphore = DispatchSemaphore(value: 0)
        let saveBox = BatBox<(success: Bool, error: String?)>((false, nil))
        PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            for (file, name) in zip(files, names) {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = name
                let ext = file.fileExtension.lowercased()
                let isRaw = ext == "dng"
                if isRaw {
                    options.uniformTypeIdentifier = UTType(filenameExtension: ext)?.identifier
                } else if ext == "heic" {
                    options.uniformTypeIdentifier = UTType.heic.identifier
                } else {
                    options.uniformTypeIdentifier = UTType.jpeg.identifier
                }
                let resourceType: PHAssetResourceType = (isRaw && files.count > 1) ? .alternatePhoto : .photo
                request.addResource(with: resourceType, data: file.data, options: options)
            }
        } completionHandler: { success, error in
            if success {
                saveBox.set((true, nil))
            } else {
                let detail = error?.localizedDescription ?? "photo library rejected the save"
                saveBox.set((false, detail))
            }
            saveSemaphore.signal()
        }
        if saveSemaphore.wait(timeout: .now() + 300) == .timedOut {
            toastFromPhotos("Files ✓ · Photos: save timed out")
            return
        }
        let outcome = saveBox.get()
        if outcome.success {
            toastFromPhotos("Saved to Photos ✓")
        } else {
            toastFromPhotos("Files ✓ · Photos: \(outcome.error ?? "failed")")
        }
    }

    private func toastFromPhotos(_ text: String) {
        DispatchQueue.main.async { [weak self] in
            self?.showToast(text)
        }
    }

    // MARK: Capability probe

    func runProbe() {
        guard !isProbing else { return }
        isProbing = true
        // UIDevice is main-actor bound; read it here before hopping off the main thread.
        let systemName = UIDevice.current.systemName
        let systemVersion = UIDevice.current.systemVersion
        let deviceModel = CapabilityProbe.machineIdentifier()
        // Run on sessionQueue so probing is serialized with live-session configuration.
        sessionQueue.async { [weak self] in
            let report = CapabilityProbe.generate(
                systemName: systemName,
                systemVersion: systemVersion,
                deviceModel: deviceModel
            )
            var fileURL: URL?
            if let data = CapabilityProbe.encode(report),
               let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            {
                let url = docs.appendingPathComponent("batcam-capability-report.json")
                do {
                    try data.write(to: url, options: [.atomic])
                    fileURL = url
                } catch {
                    fileURL = nil
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.probeReport = report
                self.probeReportURL = fileURL
                self.isProbing = false
            }
        }
    }

    // MARK: Toast

    func showToast(_ text: String) {
        if Thread.isMainThread {
            setToastOnMain(text)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.setToastOnMain(text)
            }
        }
    }

    private func setToastOnMain(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
            if self?.toast == text {
                self?.toast = nil
            }
        }
    }

    // MARK: Session notifications

    @objc private func sessionInterrupted(_ note: Notification) {
        let rawValue = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber)?.intValue ?? -1
        let reason = AVCaptureSession.InterruptionReason(rawValue: rawValue)
        let message: String
        switch reason {
        case .videoDeviceInUseByAnotherClient:
            message = "The camera is in use by another app."
        case .videoDeviceNotAvailableInBackground:
            message = "The camera paused while batcam was in the background."
        case .audioDeviceInUseByAnotherClient:
            message = "The microphone is in use by another app."
        case .videoDeviceNotAvailableWithMultipleForegroundApps:
            message = "The camera is unavailable while another app is sharing the screen."
        case .videoDeviceNotAvailableDueToSystemPressure:
            message = "The camera stopped because the iPhone is too hot. Let it cool down, then resume."
        default:
            message = "The camera session was interrupted."
        }
        DispatchQueue.main.async {
            self.interruptionMessage = message
        }
    }

    @objc private func sessionInterruptionEnded(_ note: Notification) {
        sessionQueue.async { [weak self] in
            guard let self, self.configured else { return }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            let running = self.session.isRunning
            DispatchQueue.main.async {
                self.isSessionRunning = running
                if running {
                    self.interruptionMessage = nil
                    self.errorMessage = nil
                } else {
                    self.errorMessage = "The camera could not start. Close any other camera app, then try again."
                }
            }
        }
    }

    @objc private func sessionRuntimeError(_ note: Notification) {
        let error = note.userInfo?[AVCaptureSessionErrorKey] as? AVError
        if let error, error.code == .mediaServicesWereReset {
            sessionQueue.async { [weak self] in
                guard let self, self.configured else { return }
                if !self.session.isRunning {
                    self.session.startRunning()
                }
                let running = self.session.isRunning
                DispatchQueue.main.async {
                    self.isSessionRunning = running
                    if running {
                        self.interruptionMessage = nil
                        self.showToast("Camera services restarted.")
                    } else {
                        self.errorMessage = "The camera could not restart. Tap Try Again."
                    }
                }
            }
        } else {
            let message = error?.localizedDescription ?? "Camera runtime error."
            DispatchQueue.main.async {
                self.interruptionMessage = message
                if !self.isSessionRunning {
                    self.errorMessage = message
                }
            }
        }
    }
}

/// Small lock-protected box so values can cross queues without captured `var`s.
private final class BatBox<T> {
    private let lock = NSLock()
    private var value: T

    init(_ value: T) {
        self.value = value
    }

    func get() -> T {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ newValue: T) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
}
