import SwiftUI
import UIKit

// Shipping iOS visual contract. See docs/ios-design-system.md.
enum Studio {
    static let inset: CGFloat = 16
    static let spacing: CGFloat = 16
    static let wideInset: CGFloat = 28
    static let wideSidebarInset: CGFloat = 24
    static let wideTopInset: CGFloat = 8
    static let controlHeight: CGFloat = 44
    static let rowHeight: CGFloat = 68
    static let controlRadius: CGFloat = 8
    static let mediaRadius: CGFloat = 12
    static let hairline: CGFloat = 0.5
    enum Fonts {
        static let title = Font.title2.weight(.semibold)
        static let modalTitle = Font.title3.weight(.semibold)
        static let section = Font.subheadline.weight(.semibold)
        static let body = Font.subheadline
        static let control = Font.caption.weight(.medium)
        static let primaryAction = Font.subheadline.weight(.semibold)
        static let metric = Font.title2.weight(.medium)
        static let rowMetric = Font.title3.weight(.medium)
        static let caption = Font.caption
        static let axis = Font.caption2
    }
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return uiColor(hex)
        })
    }
    static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    private static func themed(_ role: RecordPalette.Role) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(traits[RecordPaletteTrait.self].colors(dark: traits.userInterfaceStyle == .dark).value(role))
        })
    }
    static let background = themed(.background)
    static let surface = themed(.surface)
    static let ink = themed(.ink)
    static let muted = themed(.muted)
    static let accent = themed(.accent)
    static let line = themed(.line)
    static let onAccent = themed(.onAccent)
    static let success = adaptive(0x19643B, 0x80DDA1)
    static let warning = adaptive(0x855000, 0xF5C16E)
    static let heartRate = adaptive(0xD9383A, 0xFF6B6B)
}

struct StudioPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Studio.Fonts.primaryAction).foregroundStyle(Studio.onAccent)
            .padding(.horizontal, Studio.inset).frame(minHeight: Studio.controlHeight)
            .background(Studio.accent, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduceMotion), value: configuration.isPressed)
    }
}
struct StudioSecondaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Studio.Fonts.primaryAction).foregroundStyle(Studio.accent)
            .padding(.horizontal, Studio.inset).frame(minHeight: Studio.controlHeight)
            .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Studio.controlRadius).stroke(Studio.line, lineWidth: Studio.hairline))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduceMotion), value: configuration.isPressed)
    }
}

// M2: one interruptible, non-bouncy motion policy for the records workspace.
enum RecordMotion {
    static func animation(reduced: Bool) -> Animation? { reduced ? nil : .spring(duration: 0.32, bounce: 0) }
    static func row(reduced: Bool) -> AnyTransition { reduced ? .identity : .move(edge: .top).combined(with: .opacity) }
    static func press(reduced: Bool) -> Animation? { reduced ? nil : .easeOut(duration: 0.16) }
}

struct RecordPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Studio.accent)
            .font(Studio.Fonts.control)
            .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduced || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduced), value: configuration.isPressed)
    }
}

struct StudioRowPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduced || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduced), value: configuration.isPressed)
    }
}

struct StudioProgressBar: View {
    let value: Double
    let total: Double
    let tint: Color
    var height: CGFloat = 6

    private var ratio: CGFloat {
        guard total > 0 else { return 0 }
        return min(1, max(0, CGFloat(value / total)))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Studio.line.opacity(0.6))
                Capsule().fill(tint).frame(width: geometry.size.width * ratio)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct RecordFocusOutline: ViewModifier {
    let focused: Bool
    let space: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        content.overlay {
            if focused {
                RoundedRectangle(cornerRadius: Studio.controlRadius).stroke(Studio.accent, lineWidth: 1)
                    .matchedGeometryEffect(id: "entry-focus", in: space, isSource: true)
                    .allowsHitTesting(false)
            }
        }.animation(RecordMotion.animation(reduced: reduced), value: focused)
    }
}
