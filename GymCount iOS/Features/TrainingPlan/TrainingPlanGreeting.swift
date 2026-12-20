import SwiftUI

struct TrainingPlanGreeting<Summary: View>: View {
    enum Moment: Equatable {
        case unplanned, rest, ready, resume, complete
        case freeTraining

        var scene: CompanionDialogueEngine.Scene {
            switch self {
            case .unplanned: .daily
            case .ready: .plan
            case .rest: .rest
            case .resume: .partial
            case .complete: .complete
            case .freeTraining: .free
            }
        }

        var companionID: String {
            if case .freeTraining = self { return "free-training-companion" }
            return "plan-companion"
        }
    }

    var companion = CompanionPreferences()
    @Environment(\.companionSpeaker) private var speaker
    let moment: Moment
    let active: Bool
    var exercise: ExerciseType?
    @ViewBuilder var summary: Summary
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var journey: CompanionMemoryStore
    @State private var request = 0
    @State private var hitMap = CompanionTouchMap()
    @State private var contact: CompanionTouch?
    @EnvironmentObject private var plans: TrainingPlanStore

    private var cue: CompanionDialogueEngine.Cue {
        journey.dialogue.greeting(moment.scene, exercise: exercise, schedule: plans.schedule)
    }
    private var personality: CompanionPersonality {
        CompanionPersonality(character: companion.character, bond: journey.insights.bond)
    }

    private var response: CompanionDialogueEngine.Cue {
        journey.dialogue.reply(to: cue, exercise: exercise, request: request)
    }

    private var message: String { spokenLine.text }

    private var spokenLine: CompanionPersonality.Line {
        if let contact, request > 0, contact != .outfit {
            return personality.touchLine(contact, turn: request - 1)
        }
        let turn = cue.scene == .rest ? request : request / 2
        return personality.dialogueLine(response, turn: journey.dialogue.offset + turn)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !companion.isShown {
                summary.padding(.horizontal, Studio.inset).padding(.vertical, 12)
            } else if typeSize >= .xxLarge {
                // Leave the full content width for large type and long plan names.
                HStack(spacing: 0) {
                    messageLabel
                    Spacer(minLength: 0)
                    figure(width: 104, height: 128)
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
                        figure(width: width, height: bounds.size.height)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .foregroundStyle(Studio.ink)
        .padding(.horizontal, -Studio.inset)
        .onChange(of: companion.character) { _, _ in
            request = 0
            contact = nil
            hitMap = CompanionTouchMap()
        }
        .onChange(of: cue) { _, _ in request = 0 }
        .onChange(of: moment) { _, _ in request = 0 }
        .onDisappear { request = 0; speaker?.stop() }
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
        let seated = moment == .rest && !cue.celebrates
        let size = min(width * (seated ? 1.5 : 1.88), height * (seated ? 1.06 : 1.68))
        let scene = CompanionScene(character: companion.character, bond: personality.bond,
                                   feeling: journey.dialogue.feeling(for: cue),
                                   greeting: personality.gesture(for: response, tapped: request > 0),
                                   seated: seated, request: request, touch: request > 0 ? contact : nil)
        let offer = moment != .freeTraining && request == 0 && speaker?.enabled == true
            ? CompanionHomeVoice(dialogue: journey.dialogue, cue: cue, character: companion.character, restID: spokenLine.id)
            : nil
        return CompanionGreetingModel(character: companion.character, resting: seated, request: request, active: active,
                                      social: scene, hitMap: hitMap, offer: offer)
            .id(seated)
            .frame(width: size, height: size)
            .frame(width: width, height: height, alignment: seated ? .bottom : .top)
            .clipped()
            .mask(fade)
            .contentShape(Rectangle())
            .onTapGesture { location in
                let origin = CGPoint(x: (width-size)/2, y: seated ? height-size : 0)
                respond(hitMap.touch(at: location, side: size, origin: origin))
            }
            .accessibilityRepresentation {
                Button { respond() } label: { Text(companion.character.name()) }
                    .accessibilityValue(Text(message))
                    .accessibilityHint(Text(companion.character.greetingHint))
                    .accessibilityIdentifier(moment.companionID)
            }
    }

    private func respond(_ touch: CompanionTouch? = nil) {
        withAnimation(RecordMotion.press(reduced: reduced)) {
            contact = touch
            request += 1
        }
        if active { speaker?.respond(spokenLine.id) }
    }
}

struct UnplannedTrainingTitle: View {
    let today: TrainingPlanActivity.Day
    let returning: Bool
    let days: Int

    var body: some View {
        Group {
            if today.hasRecords {
                Text("今日 \(today.totalReps) 次").accessibilityIdentifier("journey-today-reps")
            } else if returning {
                if days > 0 { Text("一起练了 \(days) 天") }
            } else {
                Text("安排每周训练")
            }
        }
        .font(Studio.Fonts.title).monospacedDigit()
    }
}
