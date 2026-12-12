import SwiftUI

struct TrainingPlanGreeting<Summary: View>: View {
    enum Moment {
        case unplanned, rest, ready, resume, complete

        var greeting: String {
            switch self {
            case .unplanned, .ready: String(localized: "嗨，欢迎来训练！")
            case .rest: String(localized: "今天一起放松吧。")
            case .resume: String(localized: "回来啦，下一组我陪你！")
            case .complete: String(localized: "练完啦，击个掌！")
            }
        }

        var reply: String {
            switch self {
            case .rest: String(localized: "下次训练见！")
            case .complete: String(localized: "今天辛苦啦！")
            default: String(localized: "我陪你一下一下练。")
            }
        }
    }

    let moment: Moment
    let active: Bool
    @ViewBuilder var summary: Summary
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var request = 0

    private var message: String { request.isMultiple(of: 2) ? moment.greeting : moment.reply }
    private var hasPlan: Bool { moment != .unplanned && moment != .rest }

    var body: some View {
        Group {
            if hasPlan && typeSize < .xxLarge {
                HStack(spacing: 8) {
                    greetingButton {
                        Color.clear.frame(width: 108).frame(minHeight: 124)
                            .overlay(alignment: .bottom) { figure(size: 212, width: 108, height: 124) }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(message).font(Studio.Fonts.section).foregroundStyle(Studio.accent)
                            .fixedSize(horizontal: false, vertical: true)
                            .onTapGesture { respond() }.accessibilityHidden(true)
                        summary
                    }
                    .padding(.vertical, 12)
                    .padding(.trailing, Studio.inset)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    greetingButton { introduction }
                    summary
                }
                .padding(hasPlan ? Studio.inset : 0)
            }
        }
        .onChange(of: moment) { _, _ in request = 0 }
        .onDisappear { request = 0 }
    }

    @ViewBuilder private var introduction: some View {
        if typeSize >= .xxLarge {
            HStack(spacing: 12) {
                figure(size: 120, width: 80, height: 120)
                Text(message).font(Studio.Fonts.section).foregroundStyle(Studio.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if heightClass == .compact {
            introduction(size: 144)
        } else {
            GeometryReader { bounds in
                introduction(size: min(bounds.size.height, bounds.size.width * 0.67))
                    .frame(maxHeight: .infinity)
            }
            // Leave space for the title, actions and insets on smaller phones.
            .containerRelativeFrame(.vertical) { available, _ in
                min(252, max(146, available - 276))
            }
        }
    }

    private func introduction(size: CGFloat) -> some View {
        HStack(spacing: 8) {
            figure(size: size, width: size * 0.64, height: size)
                .overlay(alignment: .topLeading) {
                    Image(systemName: "sparkles")
                        .font(Studio.Fonts.modalTitle)
                        .foregroundStyle(Studio.accent.opacity(0.75))
                        .offset(x: size * 0.045, y: size * 0.15)
                }
            VStack(alignment: .leading, spacing: 6) {
                Text("栗栗").font(Studio.Fonts.control).foregroundStyle(Studio.accent)
                Text(message).font(Studio.Fonts.modalTitle).foregroundStyle(Studio.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Studio.inset)
            .background {
                RoundedRectangle(cornerRadius: 18).fill(Studio.surface)
                    .background(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3).fill(Studio.surface)
                            .frame(width: 15, height: 15).rotationEffect(.degrees(45))
                            .offset(x: -5)
                    }
                    .shadow(color: Studio.ink.opacity(0.06), radius: 12, y: 5)
            }
            .padding(.bottom, size * 0.2)
        }
        .frame(maxWidth: .infinity)
    }

    private func figure(size: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        CompanionGreetingModel(resting: moment == .rest, request: request, active: active)
            .frame(width: size, height: size)
            .frame(width: width, height: height, alignment: .top)
            .clipped()
            .background {
                Circle()
                    .fill(LinearGradient(colors: [Studio.accent.opacity(0.14), Studio.accent.opacity(0.015)],
                                         startPoint: .top, endPoint: .bottom))
                    .offset(y: hasPlan ? 0 : -height * 0.065)
            }
    }

    private func greetingButton<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Button(action: respond) {
            content().contentShape(Rectangle())
        }
        .buttonStyle(StudioRowPressStyle())
        .accessibilityLabel(Text("栗栗"))
        .accessibilityValue(Text(message))
        .accessibilityHint(Text("和栗栗打个招呼"))
        .accessibilityIdentifier("plan-companion")
    }

    private func respond() {
        withAnimation(RecordMotion.press(reduced: reduced)) { request += 1 }
    }
}
