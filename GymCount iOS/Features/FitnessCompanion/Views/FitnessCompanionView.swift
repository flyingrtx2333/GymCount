#if GYMCOUNT_SYNC
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The companion follows the same Watch snapshot as the counter.
struct FitnessCompanionView: View {
    var companion = CompanionPreferences()
    let workout: LiveWorkoutState
    let connected: Bool
    var strings: Bundle = .main
    var motion: PhoneLiveMotion? = nil
    var stageSide: CGFloat?
    var active = true
    var training = CompanionTraining()
    @State private var visibleBeat: CompanionTraining.Beat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var journey: CompanionMemoryStore
    @Environment(\.companionSpeaker) private var speaker
    @State private var request = 0
    @State private var reply: String?
    @State private var portraitVisible = true
    @State private var spotlight: CompanionRest?
    @State private var highFive: (id: CompanionRest.ID, time: Date)?
    @State private var answered = 0
    @State private var celebrating = false

    private var rest: CompanionRest? {
        CompanionRest(workout, character: companion.character, connected: connected, reduceMotion: reduceMotion,
                      record: training.celebrate)
    }

    private var visibleRest: CompanionRest? {
        guard scenePhase == .active, portraitVisible, active else { return nil }
        return rest
    }

    private var contact: Date? {
        guard let highFive, highFive.id == rest?.id else { return nil }
        return highFive.time
    }

    private var inviting: Bool { spotlight?.invites == true && spotlight == visibleRest && contact == nil }

    private var persona: CompanionPersonality {
        .init(character: companion.character, bond: journey.insights.bond, bundle: strings)
    }

    private func restLine(_ plan: CompanionRest) -> CompanionPersonality.Line {
        switch plan.comparison {
        case .more: return persona.setLine(plan.invites ? .moreFive : .more)
        case .same: return persona.setLine(plan.invites ? .sameFive : .same)
        case nil:
            if plan.invites { return persona.touchLine(.palm, turn: plan.character == .xinglan ? 0 : 1) }
            return persona.dialogueLine(.init(.pause), turn: journey.dialogue.offset + plan.id.group)
        }
    }

    private func respond() {
        guard connected else { return }
        let now = Date()
        if inviting, let plan = visibleRest, plan.canTap(at: now) {
            highFive = (plan.id, now)
            celebrating = true
            let reply = persona.touchLine(.palm, turn: plan.character == .xinglan ? 1 : 0)
            speaker?.highFive(reply.id, character: plan.character)
        } else if contact.map({ now.timeIntervalSince($0) >= 1.5 }) ?? true {
            celebrating = false
            spotlight = nil
            request += 1
        }
    }

    private var visibleLine: String {
        if celebrating, contact != nil, let plan = visibleRest {
            return persona.touchLine(.palm, turn: plan.character == .xinglan ? 1 : 0).text
        }
        if let plan = spotlight, plan == visibleRest, contact == nil {
            return restLine(plan).text
        }
        if connected, workout.phase == .training, let visibleBeat, visibleBeat == training.beat,
           visibleBeat.kind != .start {
            return strings.localizedString(forKey: visibleBeat.key(companion.character), value: nil, table: "Companion")
        }
        return reply ?? message
    }

    // No repeating timer. Only the bubble boundaries need a SwiftUI update.
    private func showRest(_ plan: CompanionRest?) async {
        spotlight = nil
        guard let plan, plan.end > .now, contact == nil else { return }
        do {
            try await Task.sleep(for: .seconds(max(0,plan.cue.timeIntervalSinceNow)))
            guard !Task.isCancelled, plan.end > .now else { return }
            spotlight = plan
            if motion != nil { speaker?.offer(restLine(plan).id, during: plan) }
            try await Task.sleep(for: .seconds(max(0,plan.end.timeIntervalSinceNow)))
            if !Task.isCancelled { spotlight = nil }
        } catch { return }
    }

    private var resting: Bool { workout.phase == .resting || workout.phase == .idle }
    private var motionEnabled: Bool {
        active && portraitVisible && !reduceMotion && scenePhase == .active
    }
    private var message: String {
        guard connected else { return String(localized: "我陪你等手表连接。", bundle: strings, locale: locale) }
        if resting || workout.phase == .training {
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
                                      request: request, animating: motionEnabled, strings: strings, side: stageSide ?? 120,
                                      rest: rest, contact: contact, inviting: inviting, beat: training.beat, respond: respond)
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
            if let stageSide {
                VStack(spacing: 0) {
                    portrait
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .frame(height: stageSide)
                        .contentShape(Rectangle())
                        .clipped()
                        .background {
                            LiveTrainingRoom(trainingExercise: connected && workout.phase == .training ? workout.exercise : nil)
                        }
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
        .task(id: visibleRest) { await showRest(visibleRest) }
        .task(id: training.beat) {
            visibleBeat = nil
            guard let beat = training.beat, beat.end > .now else { return }
            visibleBeat = beat
            do { try await Task.sleep(for: .seconds(max(0,beat.end.timeIntervalSinceNow))) }
            catch { return }
            if !Task.isCancelled { visibleBeat = nil }
        }
        .task(id: contact) {
            guard let contact else { return }
            try? await Task.sleep(for: .seconds(max(0,contact.timeIntervalSinceNow + 3.6)))
            if !Task.isCancelled { celebrating = false }
        }
        .onChange(of: visibleRest) { old, new in
            if old != nil && old != new {
                celebrating = false
                speaker?.stop()
            }
        }
        .sensoryFeedback(.impact(weight: companion.character == .feiyu ? .medium : .light),
                         trigger: celebrating) { _, new in new && motion != nil }
        .onChange(of: request) {
            guard connected, request > 0 else { return }
            if let rest, !reduceMotion,
               !CompanionRestMotion.allowsVoice(group: rest.id.group, elapsed: Float(-rest.start.timeIntervalSinceNow)) {
                return
            }
            speaker?.respond(tappedLine.id)
        }
        .onDisappear { speaker?.stop() }
        .task(id: moment) {
            reply = nil
            guard request != answered, connected else { return }
            answered = request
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
        return persona.dialogueLine(.init(resting ? .pause : .reply),
                                     turn: journey.dialogue.offset + request + max(0, workout.group - 1))
    }

    private var encouragement: some View {
        Button(action: respond) {
            let name = Text(companion.character.name(in: strings)).font(Studio.Fonts.control)
            let text = Text(visibleLine).fixedSize(horizontal: false, vertical: true)
            if stageSide != nil {
                HStack(spacing: 8) {
                    Image(systemName: inviting ? "hand.raised.fill" : "bubble.left.and.text.bubble.right.fill")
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
                    Image(systemName: inviting ? "hand.raised.fill" : "bubble.left").foregroundStyle(Studio.muted)
                }
                .frame(minHeight: typeSize.isAccessibilitySize ? Studio.controlHeight : 120)
                .contentShape(Rectangle())
            }
        }
        .accessibilityHint(inviting ? Text("") : Text(companion.character.cheerHint, bundle: strings))
        .accessibilityIdentifier("companion-encourage")
    }
}
#endif
