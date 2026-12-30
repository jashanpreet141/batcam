import SwiftUI
import UIKit

struct ProbeView: View {
    @ObservedObject var controller: CameraController
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        ZStack {
            Color(red: 0.025, green: 0.027, blue: 0.032)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)

                if controller.isProbing && controller.probeReport == nil {
                    loadingView
                } else if let report = controller.probeReport {
                    reportView(report)
                } else {
                    emptyView
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if controller.probeReport == nil {
                controller.runProbe()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("CAPABILITY PROBE")
                    .font(.system(size: 14, weight: .heavy))
                    .tracking(1.8)
                    .foregroundStyle(.white)
                Text("What this iPhone actually exposes to third-party apps")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(BatTheme.muted)
            }
            Spacer(minLength: 8)
            Button {
                controller.runProbe()
            } label: {
                Label("RUN AGAIN", systemImage: "arrow.clockwise")
            }
            .buttonStyle(BatCapsuleButtonStyle())
            .disabled(controller.isProbing)
            .opacity(controller.isProbing ? 0.5 : 1.0)

            Button {
                dismiss()
            } label: {
                Label("DONE", systemImage: "xmark")
            }
            .buttonStyle(BatCapsuleButtonStyle(prominent: true))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(BatTheme.accent)
            Text("Enumerating lenses, formats, frame rates and control ranges…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(BatTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Text("No capability report yet.")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
            Button {
                controller.runProbe()
            } label: {
                Label("RUN PROBE", systemImage: "waveform.path.ecg")
            }
            .buttonStyle(BatCapsuleButtonStyle(prominent: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Report

    private func reportView(_ report: CapabilityReport) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                overviewCard(report)
                exportBar

                ForEach(report.devices) { device in
                    deviceCard(device)
                }

                Text("Unsupported controls or formats are reported here instead of guessed. Export the JSON and send it back so batcam can be tuned to this exact iPhone X.")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
                    .padding(.horizontal, 2)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 1040, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func overviewCard(_ report: CapabilityReport) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("REPORT OVERVIEW")
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(1.5)
                    .foregroundStyle(BatTheme.accent)
                Spacer()
                Text(report.generatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(BatTheme.faint)
            }

            Text(report.summaryLine)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .textSelection(.enabled)

            HStack(spacing: 8) {
                statChip("DEVICES", "\(report.devices.count)")
                statChip("THERMAL", report.thermalState.uppercased())
                statChip("PRORAW", report.devices.contains(where: { $0.appleProRAWSupported }) ? "YES" : "NO")
                statChip("APPLE LOG", "UNSUPPORTED ON iPHONE X")
            }

            Text("Expected on iPhone X: DNG RAW stills, fixed aperture, 8-bit 4:2:0 video, no Apple Log or ProRes. Video pixel formats may read empty because the probe never starts a second video session. If anything differs, the JSON tells us exactly what to adapt.")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(BatTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BatTheme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(BatTheme.stroke, lineWidth: 1)
        )
    }

    private func statChip(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key)
                .font(.system(size: 8, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(BatTheme.faint)
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(0.28))
        )
    }

    private var exportBar: some View {
        HStack(spacing: 8) {
            if let url = controller.probeReportURL {
                ShareLink(item: url) {
                    Label("SHARE / EXPORT JSON", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(BatCapsuleButtonStyle(prominent: true))
            }

            Button {
                UIPasteboard.general.string = controller.probeJSONString
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    copied = false
                }
            } label: {
                Label(copied ? "COPIED" : "COPY JSON", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(BatCapsuleButtonStyle())

            Spacer(minLength: 8)

            Text(controller.probeReportURL?.lastPathComponent ?? "JSON unavailable")
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(BatTheme.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 2)
    }

    private func deviceCard(_ device: CameraDeviceReport) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(device.localizedName)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(device.deviceType) · \(device.position)")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(BatTheme.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Spacer(minLength: 4)
                Text(Formatting.aperture(device.aperture))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(BatTheme.accent)
            }

            Text(device.flagsLine)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(BatTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            detailLine("RAW PIXEL FORMATS", device.rawPixelFormats.isEmpty ? "—" : device.rawPixelFormats.joined(separator: ", "))
            detailLine("PHOTO CODECS", device.photoCodecTypes.isEmpty ? "—" : device.photoCodecTypes.joined(separator: ", "))
            detailLine("VIDEO PIXEL FORMATS", device.videoPixelFormats.isEmpty ? "not negotiated in probe (empty before video runs)" : device.videoPixelFormats.joined(separator: ", "))
            detailLine("ACTIVE MAX ZOOM", String(format: "%.1f×", device.activeMaxZoomFactor))
            detailLine("FLASH / TORCH", "\(device.hasFlash ? "flash" : "no flash") · \(device.hasTorch ? "torch" : "no torch")")

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            Text("FORMATS (\(device.formats.count))")
                .font(.system(size: 9.5, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(BatTheme.muted)

            if device.formats.isEmpty {
                Text("No formats reported.")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(BatTheme.faint)
            } else {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(device.formats) { format in
                        Text(format.summary)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BatTheme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(BatTheme.stroke, lineWidth: 1)
        )
    }

    private func detailLine(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(key)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(BatTheme.faint)
                .frame(width: 132, alignment: .leading)
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}
