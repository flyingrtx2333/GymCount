import SwiftUI
import WatchKit

// One type scale for labels, controls and supporting text across watch screens.
enum GymStyle {
    static let title = Font.system(size: 19, weight: .semibold)
    static let section = Font.system(size: 17, weight: .medium)
    static let caption = Font.system(size: 12, weight: .medium)
    static let inset: CGFloat = 10
    static let spacing: CGFloat = 6
    static let buttonHeight: CGFloat = 44
    static let body = Font.system(size: 14)
    static let button = Font.system(size: 14, weight: .semibold)
    static let detail = Font.system(size: 11)
    static let trainingCounter = Font.system(size: 40, weight: .semibold, design: .rounded)
    static let counter = Font.system(size: 38, design: .rounded).weight(.semibold)
    static let accent = Color("AccentColor")
    static let ink = Color(red: 244 / 255, green: 241 / 255, blue: 232 / 255)
    static let surface = Color(red: 35 / 255, green: 35 / 255, blue: 32 / 255)
    static let muted = Color(red: 171 / 255, green: 169 / 255, blue: 159 / 255)
    static let line = Color(red: 59 / 255, green: 59 / 255, blue: 53 / 255)
    static let onAccent = Color(red: 34 / 255, green: 32 / 255, blue: 25 / 255)
}

// One compact title row reserves the system clock and keeps content stable across states.
extension View {
    func gymPageContent() -> some View {
        padding(.horizontal, GymStyle.inset)
            .padding(.bottom, 6)
    }

    func gymNavigationTitle(_ title: String, back: (() -> Void)? = nil,
                            backIdentifier: String = "watch.back", titleFont: Font = .body,
                            fullHeightScroll: Bool = false) -> some View {
        gymScrollEdge(fullHeight: fullHeightScroll)
            .frame(maxWidth: .infinity)
            .clipped()
            .padding(.top, back == nil ? 32 : GymStyle.buttonHeight)
            .overlay(alignment: .topLeading) {
                Group {
                    if let back {
                        Button(action: back) {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left").font(.caption.weight(.semibold))
                                ViewThatFits(in: .horizontal) {
                                    Text(title).font(titleFont).fixedSize()
                                    Text(title).font(.footnote).lineLimit(2)
                                        .minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                                }
                            }
                            .frame(width: max(60, WKInterfaceDevice.current().screenBounds.width - 76),
                                   height: GymStyle.buttonHeight, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "返回"))
                        .accessibilityValue(title)
                        .accessibilityIdentifier(backIdentifier)
                    } else {
                        Text(title).font(titleFont).lineLimit(1).minimumScaleFactor(0.75)
                            .frame(width: max(60, WKInterfaceDevice.current().screenBounds.width - 76),
                                   height: GymStyle.buttonHeight, alignment: .leading)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("watch.title")
                            .allowsHitTesting(false)
                    }
                }
                .foregroundStyle(GymStyle.ink)
                .padding(.leading, 12)
            }
            .ignoresSafeArea(.container, edges: fullHeightScroll ? [.top, .bottom] : .top)
            .navigationTitle("")
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden)
    }

    @ViewBuilder
    func gymScrollEdge(fullHeight: Bool) -> some View {
        if #available(watchOS 26, *), fullHeight {
            scrollEdgeEffectHidden(true, for: .bottom)
        } else {
            self
        }
    }

    func gymPage() -> some View {
        font(GymStyle.body)
            .foregroundStyle(GymStyle.ink)
            .background(Color.black)
            .tint(GymStyle.accent)
    }
}

// Shared native controls; exercise illustrations remain vector assets.
struct GymActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(GymStyle.button)
            .foregroundStyle(configuration.role == .destructive ? Color.red : primary ? GymStyle.onAccent : GymStyle.ink)
            .frame(maxWidth: .infinity, minHeight: GymStyle.buttonHeight)
            .background(primary ? GymStyle.accent : GymStyle.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(primary ? Color.clear : GymStyle.accent.opacity(0.25), lineWidth: 0.5))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.65 : 1)
    }
}
