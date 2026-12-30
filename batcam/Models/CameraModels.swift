import AVFoundation
import Foundation

// MARK: - Lenses

enum LensKind: String, Codable, CaseIterable, Identifiable {
    case tele
    case wide
    case front

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tele: return "TELE"
        case .wide: return "WIDE"
        case .front: return "FRONT"
        }
    }

    var focalHint: String {
        switch self {
        case .tele: return "2×"
        case .wide: return "1×"
        case .front: return "SELF"
        }
    }
}

struct LensOption: Identifiable {
    let id: String
    let kind: LensKind
    let title: String
    let focalHint: String
    let aperture: Double
    let device: AVCaptureDevice
}

// MARK: - Control options

enum ExposureModeOption: String, CaseIterable, Identifiable {
    case auto = "AUTO"
    case manual = "MANUAL"

    var id: String { rawValue }
}

enum FocusModeOption: String, CaseIterable, Identifiable {
    case auto = "AF"
    case manual = "MF"

    var id: String { rawValue }
}

enum WhiteBalanceModeOption: String, CaseIterable, Identifiable {
    case auto = "AWB"
    case manual = "MANUAL"

    var id: String { rawValue }
}

enum PhotoFormatOption: String, CaseIterable, Identifiable {
    case rawPlusJpeg = "RAW+JPG"
    case raw = "RAW"
    case heic = "HEIC"

    var id: String { rawValue }
}

// MARK: - Capture results

struct CapturedFile {
    let data: Data
    let fileExtension: String
    let label: String
}

struct PhotoCaptureResult {
    let files: [CapturedFile]
    let error: String?
}

// MARK: - Formatting helpers

enum Formatting {
    static func shutter(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "—" }
        if seconds >= 0.5 {
            if abs(seconds - seconds.rounded()) < 0.02 {
                return String(format: "%.0fs", seconds)
            }
            return String(format: "%.1fs", seconds)
        }
        let denominator = max(1, Int((1.0 / seconds).rounded()))
        return "1/\(denominator)s"
    }

    static func shortShutter(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "—" }
        if seconds >= 0.5 { return String(format: "%.1fs", seconds) }
        return "1/\(max(1, Int((1.0 / seconds).rounded())))"
    }

    static func iso(_ value: Float) -> String {
        "\(max(1, Int(value.rounded())))"
    }

    static func aperture(_ value: Double) -> String {
        String(format: "f/%.1f", value)
    }

    static func zoom(_ value: Double) -> String {
        String(format: "%.1f×", value)
    }

    static func kelvin(_ value: Double) -> String {
        "\(Int(value.rounded()))K"
    }

    static func signedEV(_ value: Float) -> String {
        String(format: "%+.1f EV", value)
    }

    static func framesPerSecond(_ range: FrameRateRange) -> String {
        if abs(range.max - range.min) < 0.05 {
            return String(format: "%.0f", range.max)
        }
        return String(format: "%.0f–%.0f", range.min, range.max)
    }
}

// MARK: - Clamping

extension Comparable {
    func batClamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
