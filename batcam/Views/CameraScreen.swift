import AVFoundation
import SwiftUI

struct CameraScreen: View {
    @ObservedObject var controller: CameraController
    @State private var showPanel = true
    @State private var showProbe = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                CameraPreviewView(
                    session: controller.session,
                    onTap: { point in controller.focus(at: point) },
                    onOrientationChange: { orientation in controller.updateVideoOrientation(orientation) }
                )
                .ignoresSafeArea()

                readabilityGradients

                LiveHUD(controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 50)
                    .padding(.leading, 12)
                    .allowsHitTesting(false)

                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, 10)
                        .frame(height: 44)

                    HStack(alignment: .bottom, spacing: 0) {
                        shutterDeck
                            .padding(.leading, 10)
                            .padding(.bottom, 2)

                        Spacer(minLength: 0)

                        if showPanel {
                            ControlPanel(controller: controller)
                                .frame(
                                    width: panelWidth(for: geo.size.width),
                                    height: max(220, geo.size.height - 56)
                                )
                                .padding(.trailing, 4)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 4)
                }

                if let toast = controller.toast {
                    toastView(toast)
                }

                if let message = controller.interruptionMessage {
                    interruptionOverlay(message)
                }
            }
        }
        .fullScreenCover(isPresented: $showProbe) {
            ProbeView(controller: controller)
        }
    }

    private func panelWidth(for width: CGFloat) -> CGFloat {
        min(296, max(264, width * 0.40))
    }

    private var readabilityGradients: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Color.black.opacity(0.72), Color.black.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 88)
            Spacer(minLength: 0)
            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 124)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("batcam")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(BatTheme.accent)
                Circle()
                    .fill(controller.isSessionRunning ? BatTheme.accent : BatTheme.warn)
                    .frame(width: 6, height: 6)
                Text("LIVE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(BatTheme.muted)
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                ForEach(controller.lensOptions) { option in
                    lensChip(option)
                }
            }

            Spacer(minLength: 4)

            Button {
                controller.runProbe()
                showProbe = true
            } label: {
                Label("PROBE", systemImage: "waveform.path.ecg")
            }
            .buttonStyle(BatCapsuleButtonStyle())
            .accessibilityLabel("Open capability probe")

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showPanel.toggle()
                }
            } label: {
                Image(systemName: showPanel ? "eye.slash" : "slider.horizontal.3")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 30)
                    .background(Capsule(style: .continuous).fill(Color.black.opacity(0.55)))
                    .overlay(Capsule(style: .continuous).stroke(BatTheme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPanel ? "Hide controls" : "Show controls")
        }
    }

    private func lensChip(_ option: LensOption) -> some View {
        let selected = controller.selectedLensKind == option.kind
        return Button {
            controller.selectLens(option.kind)
        } label: {
            HStack(spacing: 5) {
                Text(option.title)
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                Text(Formatting.aperture(option.aperture))
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .opacity(0.78)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .foregroundStyle(selected ? Color.black : Color.white)
            .background(
                Capsule(style: .continuous)
                    .fill(selected ? BatTheme.accent : Color.black.opacity(0.55))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(selected ? Color.clear : Color.white.opacity(0.16), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.title) lens, \(Formatting.aperture(option.aperture))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Shutter

    private var shutterDeck: some View {
        VStack(spacing: 7) {
            Text(controller.photoFormat.rawValue)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.7)
                .foregroundStyle(BatTheme.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(Color.black.opacity(0.55)))

            Button {
                controller.capturePhoto()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 88, height: 88)
                    Circle()
                        .stroke(Color.white.opacity(0.92), lineWidth: 4)
                        .frame(width: 76, height: 76)
                    Circle()
                        .fill(controller.isCapturing ? BatTheme.accent : Color.white)
                        .frame(width: 62, height: 62)
                    if controller.isCapturing {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.black)
                    } else {
                        Image(systemName: "camera.shutter.button")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.black)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(controller.isCapturing)
            .opacity(controller.isCapturing ? 0.85 : 1.0)
            .accessibilityLabel("Take photo")

            Text(controller.isCapturing ? "SAVING…" : "TAP TO CAPTURE")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(BatTheme.muted)
        }
    }

    // MARK: Overlays

    private func toastView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(0.86))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(BatTheme.accent.opacity(0.45), lineWidth: 1)
            )
            .padding(.horizontal, 150)
            .padding(.top, 52)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .animation(.easeInOut(duration: 0.2), value: text)
    }

    private func interruptionOverlay(_ message: String) -> some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(BatTheme.warn)
                Text("CAMERA PAUSED")
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(BatTheme.warn)
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                Button {
                    controller.restartSession()
                } label: {
                    Label("RESUME CAMERA", systemImage: "arrow.clockwise")
                }
                .buttonStyle(BatCapsuleButtonStyle(prominent: true))
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.black.opacity(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BatTheme.stroke, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct LiveHUD: View {
    @ObservedObject var controller: CameraController

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                ReadoutChip(key: "ISO", value: Formatting.iso(controller.displayISO))
                ReadoutChip(key: "SHUTTER", value: Formatting.shortShutter(controller.displayShutter))
                ReadoutChip(key: "LENS", value: "\(controller.selectedLensKind.title) \(Formatting.aperture(controller.lensAperture))")
                ReadoutChip(key: "", value: controller.exposureMode == .manual ? "M" : "A", highlight: controller.exposureMode == .manual)
            }
            HStack(spacing: 5) {
                ReadoutChip(key: "FOCUS", value: controller.focusMode == .manual ? "MF" : "AF")
                ReadoutChip(key: "WB", value: controller.whiteBalanceMode == .manual ? Formatting.kelvin(controller.kelvin) : "AWB")
                ReadoutChip(key: "ZOOM", value: Formatting.zoom(controller.zoom))
                ReadoutChip(key: "FORMAT", value: controller.photoFormat.rawValue)
            }
        }
    }
}
