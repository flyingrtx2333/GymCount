import SwiftUI

struct TrainingPlanGreeting<Summary: View>: View {
    enum Moment: Equatable {
        case unplanned, rest, ready, resume, complete
        case freeTraining(String)

        var greeting: String {
            switch self {
            case .unplanned, .ready: String(localized: "嗨，欢迎来训练！")
            case .rest: String(localized: "今天一起放松吧。")
            case .resume: String(localized: "回来啦，下一组我陪你！")
            case .complete: String(localized: "练完啦，击个掌！")
            case .freeTraining(let message): message
            }
        }

        var companionID: String {
            if case .freeTraining = self { return "free-training-companion" }
            return "plan-companion"
        }

        var reply: String {
            switch self {
            case .rest: String(localized: "下次训练见！")
            case .complete: String(localized: "今天辛苦啦！")
            default: String(localized: "我陪你一下一下练。")
            }
        }
    }

    var companion = CompanionPreferences()
    let moment: Moment
    let active: Bool
    @ViewBuilder var summary: Summary
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var request = 0

    private var message: String { request.isMultiple(of: 2) ? moment.greeting : moment.reply }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !companion.isShown {
                summary.padding(.horizontal, Studio.inset).padding(.vertical, 12)
            } else if typeSize >= .xxLarge {
                // Leave the full content width for large type and long plan names.
                HStack(spacing: 0) {
                    messageLabel
                    Spacer(minLength: 0)
                    greetingButton { figure(width: 104, height: 128) }
                }
                .padding(.leading, Studio.inset)
                .background(room.opacity(0.58))
                summary.padding(.horizontal, Studio.inset)
            } else {
                ZStack(alignment: .topLeading) {
                    // The scroll view proposes its height *after* pinned controls.
                    Color.clear.containerRelativeFrame(.vertical) { available, _ in
                        if heightClass == .compact { return 168 }
                        return min(324, max(176, available - 3 * Studio.rowHeight - 10))
                    }
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            messageLabel
                            summary
                        }
                        .padding(.leading, Studio.inset + 8)
                        .padding(.bottom, 46)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .background(room)
                .overlay(alignment: .trailing) {
                    GeometryReader { bounds in
                        let width = bounds.size.width / 2
                        greetingButton { figure(width: width, height: bounds.size.height) }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .foregroundStyle(Studio.ink)
        .padding(.horizontal, -Studio.inset)
        .onChange(of: moment) { _, _ in request = 0 }
        .onDisappear { request = 0 }
    }

    private var messageLabel: some View {
        Text(message)
            .font(Studio.Fonts.section)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: Studio.controlHeight, alignment: .leading)
            .contentTransition(.opacity)
            .contentShape(Rectangle())
            .onTapGesture { respond() }
            .accessibilityHidden(true)
    }

    private var room: some View {
        Image(decorative: "TrainingRoom")
            .resizable()
            .overlay {
                // Keep window highlights behind the text subdued in either appearance.
                LinearGradient(stops: [
                    .init(color: Studio.background, location: 0),
                    .init(color: Studio.background.opacity(0.36), location: 0.25),
                    .init(color: Studio.background.opacity(0.78), location: 0.76),
                    .init(color: .clear, location: 0.84)
                ], startPoint: .top, endPoint: .bottom)
            }
            .overlay {
                if active && !reduced {
                    LinearGradient(colors: [.white, .clear], startPoint: .leading, endPoint: .trailing)
                        .keyframeAnimator(initialValue: 0.0, trigger: request) { light, value in
                            light.opacity(value)
                        } keyframes: { _ in
                            CubicKeyframe(0.12, duration: 0.28)
                            CubicKeyframe(0, duration: 0.55)
                        }
                }
            }
            .mask(fade)
            .allowsHitTesting(false)
    }

    private var fade: some View {
        LinearGradient(stops: [.init(color: .black, location: 0.89), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private func figure(width: CGFloat, height: CGFloat) -> some View {
        let seated = moment == .rest
        let size = min(width * (seated ? 1.5 : 1.88), height * (seated ? 1.06 : 1.68))
        return CompanionGreetingModel(character: companion.character, resting: seated, request: request, active: active)
            .frame(width: size, height: size)
            .frame(width: width, height: height, alignment: seated ? .bottom : .top)
            .clipped()
            .mask(fade)
    }

    private func greetingButton<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Button(action: respond) {
            content().contentShape(Rectangle())
        }
        .buttonStyle(StudioRowPressStyle())
        .accessibilityLabel(Text(companion.character.name()))
        .accessibilityValue(Text(message))
        .accessibilityHint(Text(companion.character == .lili ? "和栗栗打个招呼" : "和星澜打个招呼"))
        .accessibilityIdentifier(moment.companionID)
    }

    private func respond() {
        withAnimation(RecordMotion.press(reduced: reduced)) { request += 1 }
    }
}
