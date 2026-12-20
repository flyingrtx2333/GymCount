#if GYMCOUNT_SYNC
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The companion follows the same Watch snapshot as the counter.
struct FitnessCompanionView: View {
    struct Stage {
        let side: CGFloat
        let active: Bool
    }

    var companion = CompanionPreferences()
    let workout: LiveWorkoutState
    let connected: Bool
    var strings: Bundle = .main
    var motion: PhoneLiveMotion? = nil
    var stage: Stage? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var journey: CompanionMemoryStore
    @Environment(\.companionSpeaker) private var speaker
    @State private var request = 0
    @State private var reply: String?
    @State private var portraitVisible = true

    private var resting: Bool { workout.phase == .resting || workout.phase == .idle }
    private var motionEnabled: Bool {
        (stage?.active ?? true) && portraitVisible && !reduceMotion && scenePhase == .active
    }
    private var message: String {
        guard connected else { return String(localized: "我陪你等手表连接。", bundle: strings, locale: locale) }
        if resting || workout.phase == .training {
            let persona = CompanionPersonality(character: companion.character, bond: journey.insights.bond, bundle: strings)
            return persona.line(.init(resting ? .pause : .start), turn: journey.dialogue.offset + max(0, workout.group - 1))
        }
        return String(localized: "我在，按你的节奏来。", bundle: strings, locale: locale)
    }

    @ViewBuilder private var portrait: some View {
        let dial = CompanionWatchFace(exercise: workout.exercise.rawValue, group: workout.group,
                                      count: workout.repetitions, total: workout.total,
                                      weight: workout.exercise.equipment == .bodyweight ? nil : workout.weight,
                                      manual: workout.exercise.usesManualCounting, paused: workout.phase == .paused)
        let model = CompanionPortrait(character: companion.character, exercise: workout.exercise, dial: dial,
                                      training: connected && workout.phase == .training,
                                      resting: connected && resting, motion: motion, repetition: workout.liveRepetition,
                                      request: $request, animating: motionEnabled, strings: strings, side: stage?.side ?? 120)
        if #available(iOS 18, *) {
            model.onScrollVisibilityChange(threshold: 0.01) { portraitVisible = $0 }
        } else {
            model
        }
    }

    private struct Moment: Equatable {
        let phase: LiveWorkoutState.Phase
        let connected: Bool
        let exercise: ExerciseType
        let group: Int
        let request: Int
        let character: CompanionCharacter
        let bond: CompanionBond
    }

    var body: some View {
        let moment = Moment(phase: workout.phase, connected: connected, exercise: workout.exercise,
                            group: workout.group, request: request, character: companion.character, bond: journey.insights.bond)
        Group {
            if let stage {
                VStack(spacing: 0) {
                    portrait
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .frame(height: stage.side)
                        .contentShape(Rectangle())
                        .clipped()
                        .background { DumbbellTrainingRoom() }
                    encouragement.padding(.horizontal, Studio.inset)
                }
            } else {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    portrait
                    encouragement
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .buttonStyle(.plain)
        .onChange(of: request) {
            guard connected, request > 0 else { return }
            speaker?.respond(tappedLine.id)
        }
        .onDisappear { speaker?.stop() }
        .task(id: moment) {
            reply = nil
            guard request > 0, connected else { return }
            reply = tappedLine.text
            // Keep the visible reply aligned with the recorded line.
            if speaker?.enabled == true { return }
            #if canImport(FoundationModels)
            if #available(iOS 26, *), SystemLanguageModel.default.availability == .available,
               SystemLanguageModel.default.supportsLocale(locale) {
                let session = LanguageModelSession(instructions: "You are a friendly workout partner. Give one short, warm sentence in the requested language. No medical advice, instructions to increase effort, invented observations, or questions.")
                let tone = companion.character == .xinglan ? "gentle and observant" : "playful and upbeat"
                let style = switch journey.insights.bond {
                case .meeting: "friendly new training partner"
                case .familiar, .inSync: "familiar teammate"
                case .close, .trusted, .longtime: "warm long-term training partner"
                }
                let prompt = "Tone: \(tone), \(style). No pressure, guilt, or unverified memories. Language: \(locale.identifier). Exercise: \(workout.exercise.rawValue). Phase: \(workout.phase.rawValue). Set: \(workout.group). Reps: \(workout.repetitions)."
                if let response = try? await session.respond(to: prompt), !Task.isCancelled {
                    let line = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !line.isEmpty && line.count <= 120 { reply = line }
                }
            }
            #endif
        }
    }

    private var tappedLine: CompanionPersonality.Line {
        let persona = CompanionPersonality(character: companion.character, bond: journey.insights.bond, bundle: strings)
        return persona.dialogueLine(.init(resting ? .pause : .reply),
                                     turn: journey.dialogue.offset + request + max(0, workout.group - 1))
    }

    private var encouragement: some View {
        Button { request += 1 } label: {
            let name = Text(companion.character.name(in: strings)).font(Studio.Fonts.control)
            let text = Text(reply ?? message).fixedSize(horizontal: false, vertical: true)
            if stage != nil {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill")
                        .font(Studio.Fonts.body).foregroundStyle(Studio.accent)
                    name.foregroundStyle(Studio.accent)
                    text.font(Studio.Fonts.body).foregroundStyle(Studio.ink)
                }
                .padding(.horizontal, Studio.inset)
                .padding(.vertical, 10)
                .background(Studio.surface.opacity(0.92), in: RoundedRectangle(cornerRadius: 22))
                .frame(minHeight: Studio.controlHeight)
                .contentShape(Rectangle())
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        name
                        text.font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "bubble.left").foregroundStyle(Studio.muted)
                }
                .frame(minHeight: typeSize.isAccessibilitySize ? Studio.controlHeight : 120)
                .contentShape(Rectangle())
            }
        }
        .accessibilityHint(Text(companion.character.cheerHint, bundle: strings))
        .accessibilityIdentifier("companion-encourage")
    }
}
#endif
