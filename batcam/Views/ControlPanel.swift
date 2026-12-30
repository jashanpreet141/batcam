import Foundation
import SwiftUI

struct ControlPanel: View {
    @ObservedObject var controller: CameraController

    var body: some View {
        VStack(spacing: 0) {
            panelHeader
            divider
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    exposureSection
                    divider
                    focusSection
                    divider
                    whiteBalanceSection
                    divider
                    captureSection
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(BatTheme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BatTheme.stroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private var panelHeader: some View {
        HStack(spacing: 6) {
            Text("CONTROLS")
                .font(.system(size: 10, weight: .heavy))
                .tracking(1.5)
                .foregroundStyle(.white)
            Spacer()
            Text(controller.selectedLensKind == .front ? "FRONT CAMERA" : "\(Formatting.aperture(controller.lensAperture)) FIXED")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(BatTheme.muted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }

    // MARK: Exposure

    private var exposureSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("EXPOSURE", detail: controller.exposureMode == .manual ? "FULL MANUAL" : "AUTO + EV")
            Picker(
                "Exposure mode",
                selection: Binding(
                    get: { controller.exposureMode },
                    set: { controller.setExposureMode($0) }
                )
            ) {
                ForEach(ExposureModeOption.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if controller.exposureMode == .manual {
                BatSlider(
                    title: "ISO",
                    valueText: Formatting.iso(controller.iso),
                    value: isoBinding,
                    range: isoLogRange
                )
                BatSlider(
                    title: "SHUTTER",
                    valueText: Formatting.shutter(controller.shutterSeconds),
                    value: shutterLogBinding,
                    range: shutterLogRange
                )
                Text("ISO \(Int(controller.isoRange.lowerBound))–\(Int(controller.isoRange.upperBound))  ·  shutter \(Formatting.shutter(controller.shutterRange.lowerBound))–\(Formatting.shutter(controller.shutterRange.upperBound))")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(BatTheme.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            } else {
                BatSlider(
                    title: "EXPOSURE BIAS",
                    valueText: Formatting.signedEV(controller.evBias),
                    value: evBinding,
                    range: -Double(controller.evBiasLimit)...Double(controller.evBiasLimit),
                    step: 0.1
                )
                Text("Tap preview to focus. Switching to MANUAL starts from the current live ISO and shutter.")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Focus

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("FOCUS", detail: controller.focusMode == .manual ? "LENS POSITION" : "AUTO")
            Picker(
                "Focus mode",
                selection: Binding(
                    get: { controller.focusMode },
                    set: { controller.setFocusMode($0) }
                )
            ) {
                ForEach(FocusModeOption.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if controller.focusMode == .manual {
                BatSlider(
                    title: "FOCUS POSITION",
                    valueText: String(format: "%.2f", controller.focusSlider),
                    value: focusBinding,
                    range: 0...1,
                    step: 0.005
                )
                Text("0–1 is the lens motor position, not metres. Slide until the subject is sharp; use tap-to-focus to return to AF.")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack {
                    Text("LENS POSITION")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(BatTheme.muted)
                    Spacer()
                    Text(String(format: "%.2f", controller.displayFocus))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(BatTheme.accent)
                }
            }

            HStack(spacing: 8) {
                Button {
                    controller.refocus()
                } label: {
                    Label("AF NOW", systemImage: "scope")
                }
                .buttonStyle(BatCapsuleButtonStyle(prominent: controller.focusMode == .manual))

                Spacer(minLength: 4)

                Text("Tap preview to focus")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .lineLimit(1)
            }
        }
    }

    // MARK: White balance

    private var whiteBalanceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("WHITE BALANCE", detail: controller.whiteBalanceMode == .manual ? "LOCKED" : "AUTO")
            Picker(
                "White balance mode",
                selection: Binding(
                    get: { controller.whiteBalanceMode },
                    set: { controller.setWhiteBalanceMode($0) }
                )
            ) {
                ForEach(WhiteBalanceModeOption.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if controller.whiteBalanceMode == .manual {
                BatSlider(
                    title: "KELVIN",
                    valueText: Formatting.kelvin(controller.kelvin),
                    value: kelvinBinding,
                    range: 2000...10000,
                    step: 50
                )
                BatSlider(
                    title: "TINT",
                    valueText: String(format: "%+.0f", controller.tint),
                    value: tintBinding,
                    range: -150...150,
                    step: 5
                )
                HStack(spacing: 6) {
                    ForEach([3200.0, 5600.0, 6500.0], id: \.self) { value in
                        Button {
                            controller.setKelvin(value)
                        } label: {
                            Text("\(Int(value))K")
                        }
                        .buttonStyle(BatCapsuleButtonStyle(prominent: abs(controller.kelvin - value) < 1))
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Text("Automatic white balance. Switch to MANUAL for Kelvin and tint. Gains are clamped to the hardware range.")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Capture

    private var captureSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("CAPTURE", detail: controller.rawAvailable ? "RAW AVAILABLE" : "RAW NOT REPORTED")

            Text("STILL FORMAT")
                .font(.system(size: 9.5, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(BatTheme.muted)
            Picker(
                "Still format",
                selection: Binding(
                    get: { controller.photoFormat },
                    set: { controller.setPhotoFormat($0) }
                )
            ) {
                ForEach(controller.availablePhotoFormats) { format in
                    Text(format.rawValue).tag(format)
                }
            }
            .pickerStyle(.segmented)

            if !controller.rawAvailable {
                Text("RAW is not reported for this lens; captures fall back to HEIC (or JPEG if HEIC is unavailable).")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            BatSlider(
                title: "ZOOM",
                valueText: controller.rawFormatSelected ? "1.0× · RAW LOCK" : Formatting.zoom(controller.zoom),
                value: zoomBinding,
                range: 1.0...max(controller.maxZoom, 1.0001)
            )
            .disabled(controller.rawFormatSelected)
            .opacity(controller.rawFormatSelected ? 0.55 : 1.0)

            if controller.rawFormatSelected {
                Text("Bayer RAW is captured at 1.0× only (iPhone X hardware rule). Pick HEIC to use digital zoom.")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Image(systemName: "camera.aperture")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(BatTheme.accent)
                Text("APERTURE \(Formatting.aperture(controller.lensAperture))")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                Spacer(minLength: 4)
                Text("FIXED HARDWARE")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(BatTheme.faint)
            }

            Text("Aperture cannot be changed in software: f/2.4 on the tele lens and f/1.8 on the wide lens. Switch lenses with the chips above. batcam applies no fake sharpening or fake blur.")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(BatTheme.faint)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Image(systemName: "folder")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(BatTheme.muted)
                Text("Saves to Photos + Files › On My iPhone › batcam › Shots")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    // MARK: Bindings

    private var isoLogRange: ClosedRange<Double> {
        let low = log2(Double(max(1, controller.isoRange.lowerBound)))
        let high = log2(Double(max(1, controller.isoRange.upperBound)))
        return low...max(high, low + 0.001)
    }

    private var isoBinding: Binding<Double> {
        Binding(
            get: { log2(Double(max(1, controller.iso))) },
            set: { controller.setISO(Float(pow(2.0, $0))) }
        )
    }

    private var shutterLogRange: ClosedRange<Double> {
        let lowSeconds = max(0.000001, controller.shutterRange.lowerBound)
        let highSeconds = max(lowSeconds, controller.shutterRange.upperBound)
        let low = log2(lowSeconds)
        let high = log2(highSeconds)
        return low...max(high, low + 0.001)
    }

    private var shutterLogBinding: Binding<Double> {
        Binding(
            get: { log2(max(0.000001, controller.shutterSeconds)) },
            set: { controller.setShutterSeconds(pow(2.0, $0)) }
        )
    }

    private var evBinding: Binding<Double> {
        Binding(
            get: { Double(controller.evBias) },
            set: { controller.setEVBias(Float($0)) }
        )
    }

    private var focusBinding: Binding<Double> {
        Binding(
            get: { controller.focusSlider },
            set: { controller.setFocusPosition($0) }
        )
    }

    private var kelvinBinding: Binding<Double> {
        Binding(
            get: { controller.kelvin },
            set: { controller.setKelvin($0) }
        )
    }

    private var tintBinding: Binding<Double> {
        Binding(
            get: { controller.tint },
            set: { controller.setTint($0) }
        )
    }

    private var zoomBinding: Binding<Double> {
        Binding(
            get: { controller.zoom },
            set: { controller.setZoom($0) }
        )
    }
}
