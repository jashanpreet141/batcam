import AVFoundation
import Foundation
import UIKit

// MARK: - Report models

struct FrameRateRange: Codable, Hashable {
    let min: Double
    let max: Double
}

struct FormatReport: Codable, Identifiable {
    let id: String
    let fourCC: String
    let width: Int
    let height: Int
    let fpsRanges: [FrameRateRange]
    let minISO: Float
    let maxISO: Float
    let minShutterSeconds: Double
    let maxShutterSeconds: Double

    var pixelCount: Int { width * height }

    var fpsText: String {
        fpsRanges
            .map { Formatting.framesPerSecond($0) }
            .joined(separator: ", ")
    }

    var shutterRangeText: String {
        "\(Formatting.shutter(minShutterSeconds))–\(Formatting.shutter(maxShutterSeconds))"
    }

    var summary: String {
        "\(width)×\(height) \(fourCC)  ·  \(fpsText) fps  ·  ISO \(Int(minISO))–\(Int(maxISO))  ·  \(shutterRangeText)"
    }
}

struct CameraDeviceReport: Codable, Identifiable {
    let id: String
    let deviceType: String
    let position: String
    let localizedName: String
    let aperture: Double
    let hasFlash: Bool
    let hasTorch: Bool
    let customExposureSupported: Bool
    let lockedFocusSupported: Bool
    let lockedWhiteBalanceSupported: Bool
    let inputAttached: Bool
    let rawSupported: Bool
    let rawPixelFormats: [String]
    let photoCodecTypes: [String]
    let videoPixelFormats: [String]
    let appleProRAWSupported: Bool
    let activeMaxZoomFactor: Double
    let formats: [FormatReport]

    var displayTitle: String {
        "\(localizedName) · \(position)"
    }

    var flagsLine: String {
        var flags: [String] = []
        if !inputAttached {
            flags.append("PROBE COULD NOT ATTACH THIS DEVICE")
        }
        flags.append(customExposureSupported ? "manual exposure" : "no manual exposure")
        flags.append(lockedFocusSupported ? "manual focus" : "no manual focus")
        flags.append(lockedWhiteBalanceSupported ? "manual WB" : "no manual WB")
        flags.append(rawSupported ? "DNG RAW" : "no RAW")
        flags.append(appleProRAWSupported ? "ProRAW" : "no ProRAW")
        return flags.joined(separator: " · ")
    }
}

struct CapabilityReport: Codable {
    let schemaVersion: Int
    let generatedAt: Date
    let deviceModel: String
    let systemName: String
    let systemVersion: String
    let appVersion: String
    let appBuild: String
    let thermalState: String
    let devices: [CameraDeviceReport]

    var summaryLine: String {
        "\(deviceModel) · \(systemName) \(systemVersion) · batcam \(appVersion) (\(appBuild))"
    }
}

// MARK: - Probe

enum CapabilityProbe {
    private static let discoveryTypes: [AVCaptureDevice.DeviceType] = [
        .builtInWideAngleCamera,
        .builtInTelephotoCamera,
        .builtInUltraWideCamera,
        .builtInDualCamera,
        .builtInDualWideCamera,
        .builtInTripleCamera,
        .builtInTrueDepthCamera
    ]

    static func generate(systemName: String, systemVersion: String, deviceModel: String) -> CapabilityReport {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: discoveryTypes,
            mediaType: .video,
            position: .unspecified
        )

        let deviceReports = discovery.devices.map { probe(device: $0, index: $0.uniqueID) }
            .sorted { lhs, rhs in
                if lhs.position != rhs.position { return lhs.position < rhs.position }
                return lhs.localizedName < rhs.localizedName
            }

        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"

        return CapabilityReport(
            schemaVersion: 1,
            generatedAt: Date(),
            deviceModel: deviceModel,
            systemName: systemName,
            systemVersion: systemVersion,
            appVersion: version,
            appBuild: build,
            thermalState: thermalStateName(ProcessInfo.processInfo.thermalState),
            devices: deviceReports
        )
    }

    static func encode(_ report: CapabilityReport) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(report)
    }

    static func encodeToString(_ report: CapabilityReport) -> String {
        guard let data = encode(report) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    // MARK: Per-device probe

    private static func probe(device: AVCaptureDevice, index: String) -> CameraDeviceReport {
        let session = AVCaptureSession()
        session.beginConfiguration()
        session.sessionPreset = .photo

        var inputAdded = false
        if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            inputAdded = true
        }

        let photoOutput = AVCapturePhotoOutput()
        let hasPhotoOutput = session.canAddOutput(photoOutput)
        if hasPhotoOutput {
            session.addOutput(photoOutput)
        }

        let videoOutput = AVCaptureVideoDataOutput()
        let hasVideoOutput = session.canAddOutput(videoOutput)
        if hasVideoOutput {
            session.addOutput(videoOutput)
        }

        session.commitConfiguration()

        var rawFormats: [String] = []
        var photoCodecs: [String] = []
        var videoFormats: [String] = []
        var proRAW = false

        if hasPhotoOutput {
            rawFormats = photoOutput.availableRawPhotoPixelFormatTypes.map { fourCC($0) }
            photoCodecs = photoOutput.availablePhotoCodecTypes.map { $0.rawValue }
            proRAW = photoOutput.isAppleProRAWSupported
        }
        if hasVideoOutput {
            videoFormats = videoOutput.availableVideoPixelFormatTypes.map { fourCC($0) }
        }

        let formatReports = device.formats.enumerated().map { idx, format -> FormatReport in
            let description = format.formatDescription
            let dimensions = CMVideoFormatDescriptionGetDimensions(description)
            let subtype = CMFormatDescriptionGetMediaSubType(description)
            let ranges = format.videoSupportedFrameRateRanges.map {
                FrameRateRange(min: finite(Double($0.minFrameRate)), max: finite(Double($0.maxFrameRate)))
            }
            let rawFPS = format.videoSupportedFrameRateRanges
                .map { "\(Int($0.minFrameRate))-\(Int($0.maxFrameRate))" }
                .joined(separator: "/")
            return FormatReport(
                id: "\(index)-\(idx)-\(fourCC(subtype))-\(dimensions.width)x\(dimensions.height)-\(rawFPS)",
                fourCC: fourCC(subtype),
                width: Int(dimensions.width),
                height: Int(dimensions.height),
                fpsRanges: ranges,
                minISO: finite(format.minISO),
                maxISO: finite(format.maxISO),
                minShutterSeconds: finite(format.minExposureDuration.seconds),
                maxShutterSeconds: finite(format.maxExposureDuration.seconds)
            )
        }
        .sorted { lhs, rhs in
            if lhs.pixelCount != rhs.pixelCount { return lhs.pixelCount > rhs.pixelCount }
            let lfps = lhs.fpsRanges.map(\.max).max() ?? 0
            let rfps = rhs.fpsRanges.map(\.max).max() ?? 0
            if lfps != rfps { return lfps > rfps }
            return lhs.fourCC < rhs.fourCC
        }

        return CameraDeviceReport(
            id: device.uniqueID,
            deviceType: deviceTypeName(device.deviceType),
            position: positionName(device.position),
            localizedName: device.localizedName,
            aperture: finite(Double(device.lensAperture)),
            hasFlash: device.hasFlash,
            hasTorch: device.hasTorch && device.isTorchAvailable,
            customExposureSupported: device.isExposureModeSupported(.custom),
            lockedFocusSupported: device.isLockingFocusWithCustomLensPositionSupported,
            lockedWhiteBalanceSupported: device.isLockingWhiteBalanceWithCustomDeviceGainsSupported,
            inputAttached: inputAdded,
            rawSupported: !rawFormats.isEmpty,
            rawPixelFormats: rawFormats,
            photoCodecTypes: photoCodecs,
            videoPixelFormats: videoFormats,
            appleProRAWSupported: proRAW,
            activeMaxZoomFactor: finite(Double(device.maxAvailableVideoZoomFactor)),
            formats: formatReports
        )
    }

    // MARK: Helpers

    private static func finite(_ value: Double) -> Double {
        value.isFinite ? value : 0
    }

    private static func finite(_ value: Float) -> Float {
        value.isFinite ? value : 0
    }

    private static func fourCC(_ code: OSType) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        let text = String(bytes: bytes, encoding: .ascii) ?? "????"
        return text.trimmingCharacters(in: .whitespaces)
    }

    private static func deviceTypeName(_ type: AVCaptureDevice.DeviceType) -> String {
        switch type {
        case .builtInWideAngleCamera: return "builtInWideAngleCamera"
        case .builtInTelephotoCamera: return "builtInTelephotoCamera"
        case .builtInUltraWideCamera: return "builtInUltraWideCamera"
        case .builtInDualCamera: return "builtInDualCamera"
        case .builtInDualWideCamera: return "builtInDualWideCamera"
        case .builtInTripleCamera: return "builtInTripleCamera"
        case .builtInTrueDepthCamera: return "builtInTrueDepthCamera"
        default: return type.rawValue
        }
    }

    private static func positionName(_ position: AVCaptureDevice.Position) -> String {
        switch position {
        case .front: return "front"
        case .back: return "back"
        default: return "unspecified"
        }
    }

    private static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        var identifier = ""
        for child in mirror.children {
            guard let value = child.value as? Int8, value != 0 else { break }
            identifier.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "iPhone" : identifier
    }
}
