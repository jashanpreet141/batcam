import SwiftUI

enum BatTheme {
    static let accent = Color(red: 0.84, green: 1.0, blue: 0.25)
    static let accentSoft = Color(red: 0.84, green: 1.0, blue: 0.25).opacity(0.16)
    static let panel = Color(red: 0.035, green: 0.035, blue: 0.04).opacity(0.88)
    static let card = Color.white.opacity(0.06)
    static let stroke = Color.white.opacity(0.13)
    static let muted = Color.white.opacity(0.58)
    static let faint = Color.white.opacity(0.34)
    static let warn = Color(red: 1.0, green: 0.64, blue: 0.22)
    static let danger = Color(red: 1.0, green: 0.34, blue: 0.28)
}

struct BatCapsuleButtonStyle: ButtonStyle {
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .tracking(0.6)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        prominent
                            ? BatTheme.accent.opacity(configuration.isPressed ? 0.72 : 1.0)
                            : Color.white.opacity(configuration.isPressed ? 0.2 : 0.1)
                    )
            )
            .foregroundStyle(prominent ? Color.black : Color.white)
            .overlay(
                Capsule(style: .continuous)
                    .stroke(prominent ? Color.clear : BatTheme.stroke, lineWidth: 1)
            )
            .contentShape(Capsule(style: .continuous))
    }
}

struct BatSlider: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?

    init(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double? = nil
    ) {
        self.title = title
        self.valueText = valueText
        self._value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(1.0)
                    .foregroundStyle(BatTheme.muted)
                Spacer(minLength: 4)
                Text(valueText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(BatTheme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            if range.upperBound > range.lowerBound {
                if let step {
                    Slider(value: $value, in: range, step: step)
                        .tint(BatTheme.accent)
                } else {
                    Slider(value: $value, in: range)
                        .tint(BatTheme.accent)
                }
            } else {
                Slider(value: $value, in: range.lowerBound...(range.upperBound + 0.001))
                    .tint(BatTheme.accent)
                    .disabled(true)
            }
        }
    }
}

struct SectionHeader: View {
    let title: String
    var detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(BatTheme.accent)
            Spacer(minLength: 4)
            if let detail {
                Text(detail)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(BatTheme.faint)
                    .lineLimit(1)
            }
        }
    }
}

struct ReadoutChip: View {
    let key: String
    let value: String
    var highlight: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(BatTheme.faint)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(highlight ? Color.black : Color.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(highlight ? BatTheme.accent : Color.black.opacity(0.55))
        )
    }
}
