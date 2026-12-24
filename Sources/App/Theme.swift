import SwiftUI

/// The app's look, in one place. Every colour has a light and a dark value.
enum Theme {
    static let accent = dynamic(light: 0x5B5BD6, dark: 0x7C7CF8)
    static let accentEnd = dynamic(light: 0x8E4EC6, dark: 0xB57BF0)
    static let background = dynamic(light: 0xF5F5F8, dark: 0x121217)
    static let sidebar = dynamic(light: 0xECECF2, dark: 0x0D0D11)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x1C1C23)
    static let raised = dynamic(light: 0xEDEDF3, dark: 0x282831)
    static let stroke = Color.primary.opacity(0.08)
    static let screen = dynamic(light: 0xDFE0EA, dark: 0x0A0A0E)
    static let gradient = LinearGradient(colors: [accent, accentEnd], startPoint: .topLeading,
                                         endPoint: .bottomTrailing)

    private static func dynamic(light: Int, dark: Int) -> Color {
        func color(_ hex: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark) : color(light)
        })
    }
}

struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }
    var kind = Kind.secondary
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(kind == .primary ? Color.white : kind == .destructive ? Color.red : Color.primary)
            .background {
                switch kind {
                case .primary: Capsule().fill(Theme.gradient)
                case .secondary: Capsule().fill(Theme.raised)
                case .destructive: Capsule().fill(Color.red.opacity(0.12))
                }
            }
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var primaryPill: PillButtonStyle { PillButtonStyle(kind: .primary) }
    static var destructivePill: PillButtonStyle { PillButtonStyle(kind: .destructive) }
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .kerning(0.8)
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}

/// A title and explanation with a control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            control
        }
    }
}

struct SwitchRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden().tint(Theme.accent)
        }
    }
}

extension View {
    /// Background and accent for the smaller windows.
    func themed() -> some View {
        self.buttonStyle(.pill)
            .tint(Theme.accent)
            .background(Theme.background)
    }
}
