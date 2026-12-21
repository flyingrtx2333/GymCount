import SwiftUI
import Combine
import AVFAudio

// Simulator replay. Use this as GymCountApp.swift in an isolated copy of the
// paired iPhone target. Read tmp/encouragement-<locale>.txt in its data container.
@main struct VerifyTrainingEncouragement: App {
    @State private var result = "Running"

    var body: some Scene {
        WindowGroup {
            Text(result).task {
                guard result == "Running" else { return }
                do { result = try await replay() }
                catch { result = "FAIL \(error)" }
                let locale = Bundle.main.preferredLocalizations.first ?? "unknown"
                let choice = ProcessInfo.processInfo.environment["REPLAY_MANDARIN_VOICE"] ?? "original"
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("encouragement-\(locale)-\(choice).txt")
                try? result.write(to: file, atomically: true, encoding: .utf8)
                print(result)
            }
        }
    }

    private struct Failure: Error, CustomStringConvertible { let description: String }
    private func check(_ expectation: Bool, _ reason: String) throws {
        if !expectation { throw Failure(description: reason) }
    }

    @MainActor private func exerciseRest(_ prefs: UserDefaults, role: CompanionCharacter) throws {
        let voice = TrainingVoice(defaults: prefs)
        let speaker = voice.companionSpeaker
        let now = Date(), id = UUID()
        func state(_ phase: LiveWorkoutState.Phase, group: Int = 2) -> LiveWorkoutState {
            LiveWorkoutState(id: id, startedAt: now.addingTimeInterval(-180), exercise: .bicepCurl, weight: 10,
                             group: group, repetitions: 12, total: 22, activityAt: now.addingTimeInterval(-21.5),
                             phase: phase, previousSetReps: 10, hasRestClock: true)
        }
        let resting = state(.resting)
        let rest = CompanionRest(resting, character: role, connected: true, reduceMotion: false)!
        let line = CompanionPersonality(character: role).setLine(.moreFive).id
        voice.updateWorkout(from: nil, to: resting)
        speaker.offer(line, during: rest, at: rest.end)
        try check(!speaker.isPlaying, "Stale rest offer")
        speaker.offer(line, during: rest, at: now)
        try check(speaker.isPlaying && speaker.frame(for: role, workout: true) != nil, "Missing rest lips")
        voice.updateWorkout(from: resting, to: resting)
        try check(speaker.isPlaying, "Rest snapshot interrupted speech")
        voice.updateWorkout(from: resting, to: state(.training, group: 3))
        try check(!speaker.isPlaying, "Rest survived the next set")
        let fresh = TrainingVoice(defaults: prefs)
        fresh.speak(.count(1), audible: true, duringTraining: true)
        fresh.companionSpeaker.offer(line, during: rest, at: now)
        try check(!fresh.companionSpeaker.isPlaying, "Rest interrupted a count")
        fresh.stop()
        for key in ["training.voice.rest","training.live.voice","training.voice.encouragement","training.companion.visible"] {
            prefs.set(false, forKey: key)
            let quiet = CompanionSpeaker(defaults: prefs)
            quiet.offer(line, during: rest, at: now)
            try check(!quiet.isPlaying, "Rest ignored " + key)
            prefs.removeObject(forKey: key)
        }
        let once = CompanionSpeaker(defaults: prefs)
        once.offer(line, during: rest, at: now)
        try check(once.isPlaying, "Silent offer")
        once.stop()
        once.offer(line, during: rest, at: now)
        try check(!once.isPlaying, "Duplicate offer")
    }

    @MainActor private func exerciseCompanionSwitch() async throws {
        let suite = "PartnerReplay." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let voice = TrainingVoice(defaults: prefs)
        let speaker = voice.companionSpeaker
        defer { voice.stop() }
        let bank = try TrainingVoice.loadRecordings(named: "CompanionVoice-zh")
        let tracks = try JSONDecoder().decode([String: [String: Data]].self, from:
            Data(contentsOf: Bundle.main.url(forResource: "CompanionSpeech", withExtension: "json")!))
        try check(Set(tracks["CompanionVoice-zh"]!.keys) == Set(bank.keys), "Interaction track mismatch")
        for (resource, timeline) in tracks {
            var clips = try TrainingVoice.loadRecordings(named: resource)
            if resource.hasPrefix("TrainingAudio") {
                let coach = resource.replacingOccurrences(of: "TrainingAudio", with: "TrainingCoach")
                clips.merge(try TrainingVoice.loadRecordings(named: coach)) { first, _ in first }
            }
            try check(Set(clips.keys) == Set(timeline.keys), "Timeline keys differ for \(resource)")
            for (key, data) in clips {
                let duration = try AVAudioPlayer(data: data).duration
                let bytes = timeline[key]!
                let span = Double(bytes.count) / 150
                try check(CompanionSpeech(bytes) != nil && abs(span - duration) < 0.08,
                          "Timeline drift \(resource)/\(key) player \(duration), track \(span)")
            }
        }
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 4, day: 21, hour: 10))!
        let engine = CompanionDialogueEngine(memory: CompanionMemory(), insights: CompanionTrainingInsights(), now: now)
        let greeting = CompanionHomeVoice(dialogue: engine, cue: .init(.hello), character: .xinglan, restID: "")!
        speaker.greet(greeting)
        try check(speaker.isPlaying && !greeting.isDue(in: prefs), "No first greeting")
        speaker.stop()
        let reopened = CompanionSpeaker(defaults: prefs)
        reopened.greet(greeting)
        try check(!reopened.isPlaying, "Repeated daily greeting after reopening")
        for (id, data) in bank {
            let clip = try AVAudioPlayer(data: data)
            try check(clip.duration > 0.15 && clip.duration < 6, "Invalid interaction \(id)")
        }
        for role in CompanionCharacter.allCases {
            prefs.set(role.rawValue, forKey: CompanionCharacter.selectionKey)
            try exerciseRest(prefs, role: role)
            let expected: MandarinCoachingVoice = role == .xinglan ? .xiaoY : .feiyu
            try check(speaker.play(role.rawValue + ".welcome"), "Silent welcome \(role)")
            let other: CompanionCharacter = role == .feiyu ? .xinglan : .feiyu
            try check(speaker.frame(for: other, workout: false) == nil, "Wrong character speaking")
            var openings: [Float] = []
            for _ in 0..<15 {
                try await Task.sleep(for: .milliseconds(35))
                if let frame = speaker.frame(for: role, workout: false) { openings.append(frame.jaw) }
            }
            try check(openings.count > 6 && openings.max()! - openings.min()! > 0.12, "Static mouth during playback")
            let persona = CompanionPersonality(character: role)
            for touch in CompanionTouch.allCases {
                for turn in 0...2 {
                    let line = persona.touchLine(touch, turn: turn)
                    try check(bank[line.id] != nil, "Missing \(line.id)")
                }
            }
            let head = persona.touchLine(.head, turn: 0).id
            try check(speaker.play(head) && speaker.isPlaying, "Silent touch \(head)")
            voice.speak(.count(8), audible: true, duringTraining: true)
            try check(!speaker.isPlaying && !speaker.play(head), "Count priority lost")
            try check(speaker.frame(for: role, workout: false) == nil &&
                      speaker.frame(for: role, workout: true) != nil, "Count did not replace interaction")
            speaker.respond(persona.touchLine(.palm, turn: 0).id)
            voice.stop()
            try await Task.sleep(for: .milliseconds(290))
            try check(!speaker.isPlaying && speaker.frame(for: role, workout: true) == nil, "Cancelled reply resurfaced")
            try check(voice.loadedResource == expected.resource, "Count voice mismatch \(role)")
            voice.stop()
            voice.speak(.restAdvice(.suggest, seconds: 90), audible: true, duringTraining: false)
            try check(voice.loadedResource == expected.resource, "Rest voice mismatch \(role)")
            voice.stop()
        }
        // The trailing hit wins, but not a stale hit from the previous role.
        speaker.play("feiyu.welcome")
        speaker.respond("feiyu.touch.palm.0")
        speaker.respond("feiyu.touch.watch.0")
        try await Task.sleep(for: .milliseconds(350))
        try check(speaker.frame(for: .feiyu, workout: false) != nil && speaker.isPlaying, "Dropped burst response")
        voice.stop()
        for key in ["training.live.voice", "training.voice.encouragement", "training.companion.visible"] {
            prefs.set(false, forKey: key)
            try check(!speaker.play("feiyu.welcome"), "Expected silence for \(key)")
            prefs.removeObject(forKey: key)
        }
        prefs.set(MandarinCoachingVoice.original.rawValue, forKey: MandarinCoachingVoice.preferenceKey)
        prefs.set(false, forKey: "training.companion.visible")
        try check(MandarinCoachingVoice.current(in: prefs) == .original, "Hidden partner overrode coaching")
        prefs.set(true, forKey: "training.companion.visible")
        try check(MandarinCoachingVoice.current(in: prefs) == .feiyu, "Voice not restored on show")
        prefs.set(false, forKey: MandarinCoachingVoice.followKey)
        try check(MandarinCoachingVoice.current(in: prefs) == .original, "Manual preference lost")
        for language in ["en", "ko", "ja"] {
            let other = CompanionSpeaker(defaults: prefs, language: language)
            try check(!other.play("feiyu.welcome"), "Mandarin leaked into \(language)")
        }
    }

    @MainActor private func replay() async throws -> String {
        let defaults = UserDefaults(suiteName: "VoiceReplay." + UUID().uuidString)!
        defaults.set(false, forKey: "training.live.voice")
        defaults.set(false, forKey: MandarinCoachingVoice.followKey)
        if let choice = ProcessInfo.processInfo.environment["REPLAY_MANDARIN_VOICE"] {
            try check(MandarinCoachingVoice.resolve(choice).rawValue == choice, "Requested voice is missing")
            defaults.set(choice, forKey: MandarinCoachingVoice.preferenceKey)
        }
        let live = PhoneLiveTraining(defaults: defaults)
        var history: [String] = []
        let observation = live.$caption.compactMap { $0 }.sink { history.append($0) }
        defer { observation.cancel(); live.reset() }
        let lines = Set(TrainingVoice.Encouragement.allCases.map(\.text))
        try check(lines.count == TrainingVoice.Encouragement.allCases.count, "Expected distinct localized encouragements")
        try check(MandarinCoachingVoice.resolve("removed-pack") == .original, "Unavailable voice fallback")
        if Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true {
            let probe = TrainingVoice(defaults: defaults)
            let saved = defaults.string(forKey: MandarinCoachingVoice.preferenceKey)
            try check(MandarinCoachingVoice.available.contains(.xiaoY), "Missing 小Y")
            try check(MandarinCoachingVoice.available.contains(.feiyu), "Missing Feiyu")
            try await exerciseCompanionSwitch()
            for voice in MandarinCoachingVoice.available + [.original] {
                defaults.set(voice.rawValue, forKey: MandarinCoachingVoice.preferenceKey)
                probe.speak(.restAdvice(.suggest, seconds: 90), audible: true, duringTraining: false)
                try check(probe.loadedResource == voice.resource, "The next cue still used the previous voice")
                probe.stop()
                probe.speak(.count(5), audible: true, duringTraining: true)
                try check(probe.loadedResource == voice.resource, "Count and coaching voice disagree")
                probe.stop()
            }
            defaults.set(saved, forKey: MandarinCoachingVoice.preferenceKey)
        }
        for (name, korean) in [("TrainingAudio-en", false), ("TrainingAudio-ko", true)] {
            let bank = try TrainingVoice.loadRecordings(named: name)
            for key in ["count-100", "group-101", "reps-10000", "finish-1234"] {
                let fragments = TrainingSpeechFragments.numberFragments(for: key, korean: korean)
                try check(!fragments.isEmpty && fragments.allSatisfy { bank[$0] != nil }, "Missing \(name) components for \(key)")
            }
            for exercise in ExerciseType.liveOptions {
                for kind in ["begin", "exercise", "completed"] {
                    try check(bank[kind + "-" + exercise.rawValue] != nil, "Missing \(name) \(kind) \(exercise)")
                }
            }
            for cue in ["daily-goal", "rest-thirty", "encourage-tenReps", "completed-front_raise", "begin-bulgarian_split_squat"] {
                try check(bank[cue] != nil, "Missing \(name) cue \(cue)")
            }
        }
        let probe = TrainingVoice(defaults: defaults)
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        let coaching = TrainingCoach.Catalog.bundled
        var deck = TrainingCoach()
        for exercise in ExerciseType.trainingOptions.filter(\.canStartWorkout) {
            let options = coaching.exercises[exercise.rawValue] ?? []
            let first = (0..<12).compactMap { _ in deck.draw(for: exercise) }
            try check(Set(first) == Set(options) && Set(first).count == 12, "Incomplete tip deck for \(exercise)")
            try check(first.last != deck.draw(for: exercise), "Immediate tip repeat for \(exercise)")
            for key in options {
                try check(coaching.text(key, language: language)?.isEmpty == false, "Missing hint \(key)")
            }
        }
        let stockCoach = try TrainingVoice.loadRecordings(named: "TrainingCoach-zh")
        for locale in ["zh", "zh-xiaoy", "zh-feiyu", "en", "ko"] {
            let audio = try TrainingVoice.loadRecordings(named: "TrainingCoach-" + locale)
            try check(Set(audio.keys) == Set(coaching.lines.keys.map { "coach-" + $0 }), "Incomplete coaching audio")
            for (key, data) in audio {
                if locale == "zh-xiaoy" || locale == "zh-feiyu" {
                    try check(data != stockCoach[key], "Default recording in \(locale) pack: \(key)")
                }
                let clip = try AVAudioPlayer(data: data)
                try check(clip.duration > 0 && clip.duration < 5, "Invalid clip \(key)")
            }
        }
        let benchTips = Set((coaching.exercises["bench_press"] ?? []).compactMap { coaching.text($0, language: language) })
        let expectedResource: String? = language == "ja" ? nil : language.hasPrefix("zh")
            ? MandarinCoachingVoice.resolve(defaults.string(forKey: MandarinCoachingVoice.preferenceKey)).resource
            : (language == "ko" ? "TrainingAudio-ko" : "TrainingAudio-en")
        probe.speak(.count(1), audible: true, duringTraining: true)
        try check(probe.loadedResource == expectedResource, "Unexpected workout voice for \(language)")
        probe.stop()
        for (cue, variants) in [(LiveWorkoutCue.continueAfterRest, 4), (.rest60, 3), (.rest90, 3), (.rest120, 3), (.dailyGoal, 4), (.rest, 4),
                                (.idle, 3), (.pause, 3), (.resume, 3), (.review, 3)] {
            var captions: [String] = []
            probe.onCaption = { if let text = $0 { captions.append(text) } }
            for _ in 0...variants { probe.speak(cue, audible: false, duringTraining: false) }
            try check(Set(captions.prefix(variants)).count == variants && captions.first == captions.last,
                      "Missing or repeated variation for \(cue)")
        }
        probe.onCaption = nil
        var previewSample: Data?
        for voice in MandarinCoachingVoice.available {
            try check(MandarinCoachingVoice.resolve(voice.rawValue) == voice, "Bundled voice not selectable: \(voice)")
            guard let url = Bundle.main.url(forResource: voice.resource, withExtension: "json") else {
                throw Failure(description: "Missing audio resource: \(voice.resource)")
            }
            var bank = try JSONDecoder().decode([String: Data].self, from: Data(contentsOf: url))
            let expectedTips = try TrainingVoice.loadRecordings(named: voice.coachingResource)
            bank.merge(expectedTips) { _, tip in tip }
            let sections = try await MandarinRecordingSection.load(voice: voice, traditional: language == "zh-Hant")
            let recordings = sections.flatMap(\.recordings)
            try check(sections.first { $0.id == .rest }?.recordings.count == 6, "Missing rest advice previews")
            try check(recordings.filter { $0.id.hasPrefix("coach-") }.count == 81, "Missing coach previews")
            try check(recordings.count == bank.count && Set(recordings.map(\.id)) == Set(bank.keys), "Library omitted or duplicated a clip")
            let counting = sections.first { $0.id == .counting }?.recordings ?? []
            try check(counting.map(\.id) == (1...99).map { "count-\($0)" }, "Missing or misordered counts for \(voice)")
            let completions = sections.first { $0.id == .completion }?.recordings ?? []
            try check(Set(completions.map(\.id)) == Set((0...60).map { "finish-\($0)" }), "Missing complete spoken summaries for \(voice)")
            for recording in recordings {
                try check(recording.title != recording.id && recording.audio == bank[recording.id], "Wrong transcript or voice for \(recording.id)")
                let player = try AVAudioPlayer(data: recording.audio)
                try check(player.duration > 0, "Undecodable recording: \(recording.id)")
            }
            guard let count = bank["count-5"], let coaching = bank["encourage-rhythm"] else {
                throw Failure(description: "Missing preview fixtures")
            }
            try check(live.toggleVoicePreview(id: "encourage-rhythm", audio: coaching), "Could not start an individual preview")
            live.setConnection(.waiting)
            live.reset()
            try check(live.previewingClip == "encourage-rhythm", "An idle Watch status stopped local audio")
            try check(live.toggleVoicePreview(id: "count-5", audio: count) && live.previewingClip == "count-5", "Could not replace a playing recording")
            try check(live.toggleVoicePreview(id: "count-5", audio: count) && live.previewingClip == nil, "Tapping the same recording did not stop it")
            try check(live.toggleVoicePreview(id: "count-5", audio: count), "Could not restart recording")
            let end = ContinuousClock.now + .seconds(3)
            while live.previewingClip != nil && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(20)) }
            try check(live.previewingClip == nil && history.isEmpty, "Preview failed to end or generated a workout caption")
            previewSample = coaching
            for line in TrainingVoice.Encouragement.allCases {
                try check(bank["encourage-\(line.rawValue)"]?.isEmpty == false, "Missing \(line) in \(voice)")
            }
            for key in ["count-100", "group-13", "reps-102", "finish-9999"] {
                let parts = TrainingSpeechFragments.mandarinFragments(for: key, in: bank)
                try check(!parts.isEmpty && parts.allSatisfy { bank[$0]?.isEmpty == false }, "Missing pieces for \(key) in \(voice)")
            }
            try check(TrainingSpeechFragments.mandarinFragments(for: "finish-12", in: bank) == ["finish-prefix", "reps-12"], "Recorded completion quantity")
            try check(TrainingSpeechFragments.mandarinFragments(for: "group-13", in: bank) == ["set-prefix", "count-10", "count-3", "set-unit"], "Group number order")
        }
        var id = UUID()
        let start = Date()
        var lastSent = 0.0
        func send(_ phase: LiveWorkoutState.Phase, group: Int = 1, reps: Int, total: Int,
                  marker: UUID? = nil, announce: Bool = true, age: TimeInterval = 0) {
            let now = Date()
            lastSent = max(now.timeIntervalSince1970, lastSent + 0.00001)
            let state = LiveWorkoutState(id: id, startedAt: start, exercise: .benchPress, weight: 40,
                                         group: group, repetitions: reps, total: total, activityAt: now,
                                         phase: phase, liveRepetition: marker)
            let update = LiveWorkoutUpdate(sentAt: lastSent, state: state)
            live.receive(update, announce: announce, now: now.addingTimeInterval(age))
        }
        func countText(_ n: Int) -> String { String(localized: "\(n) 次") }
        // Real transition, freshness and de-duplication paths, without waiting for the wall clock.
        do {
            let replay = PhoneLiveTraining(defaults: defaults)
            var spoken: [String] = []
            let token = replay.$caption.compactMap { $0 }.sink { spoken.append($0) }
            defer { token.cancel(); replay.reset() }
            var sessionID = UUID()
            var repAt = Date()
            func rest(_ stage: RestAdvice?, after elapsed: Double, age: Double = 0, announce: Bool = true) {
                let timestamp = repAt.addingTimeInterval(elapsed)
                let state = LiveWorkoutState(id: sessionID, startedAt: repAt, exercise: .bicepCurl, weight: 5,
                    group: 1, repetitions: 10, total: 10, activityAt: repAt,
                    phase: stage == nil ? .training : .resting, restAdvice: stage)
                replay.receive(.init(sentAt: timestamp.timeIntervalSince1970, state: state),
                               announce: announce, now: timestamp.addingTimeInterval(age))
            }
            rest(nil, after: 0, announce: false)
            rest(.suggest, after: 15, announce: false)
            rest(.suggest, after: 30)
            rest(.prepare, after: 75)
            rest(.prepare, after: 75.1, announce: false)
            rest(.ready, after: 90)
            let expected = ["rest90", "soon", "ready"].compactMap { coaching.text($0, language: language) }
            try check(spoken == expected && spoken.count == 3, "Wrong rest script \(spoken)")
            sessionID = UUID()
            repAt = repAt.addingTimeInterval(120)
            rest(nil, after: 0, announce: false)
            rest(.suggest, after: 26)
            rest(.prepare, after: 75, age: 8)
            rest(.ready, after: 105)
            try check(spoken == expected, "Replayed an expired prompt")
        }
        do {
            let manual = TrainingVoice(defaults: defaults)
            let state = LiveWorkoutState(id: id, startedAt: start, exercise: .russianTwist, weight: 0,
                group: 1, repetitions: 0, total: 0, activityAt: start, phase: .training)
            var hint = ""
            manual.onCaption = { hint = $0 ?? "" }
            manual.updateWorkout(from: nil, to: state)
            manual.speak(.begin(.russianTwist), audible: false, duringTraining: true)
            let tips = (coaching.exercises["russian_twist"] ?? []).compactMap { coaching.text($0, language: language) }
            try check(tips.contains { hint.hasSuffix($0) }, "No guidance for manual mode")
            manual.speak(.restAdvice(.prepare, seconds: 60), audible: true, duringTraining: false)
            manual.speak(.count(1), audible: true, duringTraining: true)
            try check(hint == countText(1), "A rest prompt blocked a count")
            manual.stop()
        }
        func verifySpacing(_ cues: [(Int, String)]) throws {
            try check(!cues.isEmpty && (3...4).contains(cues[0].0), "First cue out of range: \(cues)")
            try check(cues.count >= 2, "Missing second cue: \(cues), recent captions: \(history.suffix(16))")
            for (previous, next) in zip(cues, cues.dropFirst()) {
                try check((5...8).contains(next.0 - previous.0) && previous.1 != next.1, "Cue spacing or repeat: \(cues)")
            }
        }

        if let previewSample {
            try check(live.toggleVoicePreview(id: "encourage-rhythm", audio: previewSample), "Could not preview before training")
        }
        send(.training, reps: 0, total: 0, announce: false)
        if let previewSample {
            try check(live.previewingClip == nil && !live.toggleVoicePreview(id: "encourage-rhythm", audio: previewSample), "The preview competed with a live workout")
        }
        var silent: [(Int, String)] = []
        for i in 1...(8 * lines.count + 4) {
            let group = (i - 1) / 2 + 1, reps = (i - 1) % 2 + 1, marker = UUID()
            send(.training, group: group, reps: reps, total: i, marker: marker, announce: !i.isMultiple(of: 2))
            let parts = (live.caption ?? "").components(separatedBy: " · ")
            try check(parts.first == countText(reps), "Missing muted count \(i)")
            if parts.count > 1 {
                try check(parts.count == 2 && lines.contains(parts[1]), "Unexpected caption \(parts)")
                silent.append((i, parts[1]))
            }
            let before = history.count
            send(.training, group: group, reps: reps, total: i, marker: marker)
            try check(history.count == before, "Duplicate push or status cue")
            if reps == 2 { send(.resting, group: group, reps: reps, total: i, marker: marker) }
        }
        try verifySpacing(silent)
        try check(Set(silent.prefix(TrainingVoice.Encouragement.neutral.count).map(\.1)) == Set(TrainingVoice.Encouragement.neutral.map(\.text)), "The first cycle skipped or repeated a phrase")

        id = UUID()
        send(.training, reps: 0, total: 0, announce: false)
        let before = history.count
        for i in 1...4 { send(.training, reps: i, total: i) }
        for i in 5...8 { send(.training, reps: i, total: i, marker: UUID(), age: 9) }
        try check(history.count == before, "Corrections or stale messages spoke")
        for i in 9...10 {
            send(.training, reps: i, total: i, marker: UUID())
            let expected = i == 10 ? countText(i) + " · " + TrainingVoice.Encouragement.tenReps.text : countText(i)
            try check(live.caption == expected, "Unexpected count or milestone after a stale update")
        }

        // Use Watch timestamps even when the device delivers all updates together.
        for (exercise, expected) in [(ExerciseType.benchPress, TrainingVoice.Encouragement.benchBeat),
                                     (.squat, .squatBeat),
                                     (.deadlift, .deadliftBeat),
                                     (.overheadPress, .barPressBeat),
                                     (.dumbbellShoulderPress, .shoulderBeat),
                                     (.barbellRow, .rowBeat),
                                     (.bicepCurl, .curlBeat),
                                     (.hammerCurl, .hammerBeat),
                                     (.frontRaise, .frontBeat),
                                     (.lateralRaise, .lateralBeat),
                                     (.bulgarianSplitSquat, .splitBeat)] {
            let voice = TrainingVoice()
            var caption = ""
            voice.onCaption = { caption = $0 ?? "" }
            var previous: LiveWorkoutState?
            var observed: [String] = []
            for rep in 0...24 {
                let current = LiveWorkoutState(id: id, startedAt: start, exercise: exercise, weight: 10,
                    group: 2, repetitions: rep, total: 24 + rep, activityAt: start.addingTimeInterval(Double(rep * 2)),
                    phase: .training, liveRepetition: rep == 0 ? nil : UUID(), previousSetReps: 24)
                voice.updateWorkout(from: previous, to: current)
                if rep > 0 { voice.speak(.count(rep), audible: false, duringTraining: true); observed.append(caption) }
                previous = current
            }
            try check(observed.contains { $0.hasSuffix(expected.text) }, "Missing exercise-specific cadence")
            try check(caption.hasSuffix(TrainingVoice.Encouragement.matchedSet.text), "Missing previous-set milestone")
        }

        for (gap, expected) in [(5.0, TrainingVoice.Encouragement.slower), (12.0, .backAgain)] {
            let voice = TrainingVoice()
            var captions: [String] = []
            voice.onCaption = { if let text = $0 { captions.append(text) } }
            var previous: LiveWorkoutState?
            var time = start
            for rep in 1...15 {
                let delayed = rep.isMultiple(of: 3)
                time.addTimeInterval(delayed ? gap : 2)
                let current = LiveWorkoutState(id: id, startedAt: start, exercise: .bicepCurl, weight: 5,
                    group: 1, repetitions: rep, total: rep, activityAt: time, phase: .training, liveRepetition: UUID())
                voice.updateWorkout(from: previous, to: current)
                if delayed { voice.speak(.count(rep), audible: false, duringTraining: true) }
                previous = current
            }
            try check(captions.contains { $0.hasSuffix(expected.text) }, "Missing slow or resumed cadence cue")
        }

        live.toggleVoice()
        id = UUID()
        send(.training, reps: 0, total: 0, announce: false)
        var audible: [(Int, String)] = []
        for i in 1...13 {
            if i == 7 { send(.resting, reps: 6, total: 6, announce: false) }
            let group = i <= 6 ? 1 : 2
            let reps = i <= 6 ? i : i - 6
            send(.training, group: group, reps: reps, total: i, marker: UUID())
            try check(live.caption == countText(reps), "A spoken line blocked count \(reps) in set \(group)")
            // Advance immediately when encouragement starts, while its audio is still playing.
            let deadline = ContinuousClock.now + .milliseconds(1100)
            while ContinuousClock.now < deadline {
                if let text = live.caption, lines.contains(text) || benchTips.contains(text) {
                    audible.append((i, text))
                    break
                }
                try await Task.sleep(for: .milliseconds(15))
            }
        }
        try verifySpacing(audible)
        try check(audible.contains { benchTips.contains($0.1) }, "No exercise guidance between counts")

        // A burst keeps the current count and the newest pending count. Saving drops
        // even the newest pending count, so a user never hears reps after the set.
        var tail: [String] = []
        for saveImmediately in [false, true] {
            id = UUID()
            send(.training, reps: 0, total: 0, announce: false)
            live.toggleVoice()
            for i in 1...3 { send(.training, reps: i, total: i, marker: UUID()) }
            live.toggleVoice()
            let saving = history.count
            for i in 4...8 { send(.training, reps: i, total: i, marker: UUID()) }
            if !saveImmediately {
                let deadline = ContinuousClock.now + .seconds(3)
                while history.last != countText(8), ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(20))
                }
            }
            send(.saving, reps: 8, total: 8, announce: false)
            try await Task.sleep(for: .seconds(1))
            tail = Array(history.dropFirst(saving))
            let expected = (saveImmediately ? [4] : [4, 8]).map(countText)
            try check(tail == expected, "Expected \(expected), heard \(tail) after burst")
        }

        // Finishing with counts still queued must give the completion report priority.
        id = UUID()
        send(.training, reps: 8, total: 8, announce: false)
        for i in 9...12 { send(.training, reps: i, total: i, marker: UUID()) }
        send(.saving, reps: 12, total: 12, announce: false)
        let finishStart = history.count
        let now = Date()
        let final = LiveWorkoutState(id: id, startedAt: start, exercise: .lateralRaise, weight: 5,
            group: 1, repetitions: 12, total: 12, activityAt: now, phase: .finished,
            completedExercises: [.init(exercise: .lateralRaise, reps: 12)])
        live.receive(.init(sentAt: max(now.timeIntervalSince1970, lastSent + 0.00001), state: final), announce: true)
        live.setConnection(.waiting)
        live.dismissFinishedWorkout()
        live.reset()
        let deadline = ContinuousClock.now + .seconds(5)
        while history.last != countText(12), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try check(Array(history.dropFirst(finishStart)) == [ExerciseType.lateralRaise.recordName, countText(12)],
                  "Disconnect or reset interrupted the completion sequence")
        // The quantity has just started. A second reset must let it play out.
        live.reset()
        try check(live.caption == countText(12), "Reset stopped the completion quantity")
        return "PASS\nUnique encouragements: \(lines.count)\nMuted cues: \(silent.count)\nSpoken: \(audible)\nSaving: \(tail)"
    }
}
