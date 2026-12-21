#if GYMCOUNT_SYNC
import Foundation

extension LiveWorkoutState.ExerciseTotal {
    var completionText: String {
        let name = exercise.recordName
        return reps == 1 ? String(localized: "完成，\(name) 1 次。") : String(localized: "完成，\(name) \(reps) 次。")
    }
}

@MainActor
final class TrainingPromptFactory {
    private let language: String
    private var coach = TrainingCoach()

    init(language: String) { self.language = language }

    struct Prompt {
        enum Kind { case message, count, encouragement, completion, advice }
        let clip: String
        let fallback: String
        let kind: Kind
        let caption: String
        var repetitionAt: Date?

        static func timelyCount(at event: Date, now: Date) -> Bool {
            (-5...2).contains(now.timeIntervalSince(event))
        }

        func isTimely(at now: Date) -> Bool {
            repetitionAt.map { Self.timelyCount(at: $0, now: now) } ?? true
        }

        init(_ clip: String, _ fallback: String, kind: Kind = .message, caption: String? = nil) {
            self.caption = caption ?? fallback
            self.clip = clip
            self.fallback = fallback
            self.kind = kind
        }
    }

    private func count(_ reps: Int) -> Prompt {
        // Keep fast Japanese counts short and avoid ambiguous standalone readings (4, 7, 9).
        let spoken: String
        if language == "ja" {
            let kana = ["ゼロ", "いち", "に", "さん", "よん", "ご", "ろく", "なな", "はち", "きゅう", "じゅう"]
            spoken = kana.indices.contains(reps) ? kana[reps] : String(reps)
        } else {
            spoken = reps.formatted(.number.grouping(.never))
        }
        return Prompt("count-\(reps)", spoken, kind: .count, caption: String(localized: "\(reps) 次"))
    }

    func prompts(for cue: LiveWorkoutCue, clips: [String: Data]) -> [Prompt] {
        if case .finish(let exercises?, _) = cue {
            return exercises.flatMap { item -> [Prompt] in
                let intro = "completed-\(item.exercise.rawValue)"
                let quantity = "reps-\(item.reps)"
                guard clips[intro] != nil else {
                    return [Prompt("", item.completionText, kind: .completion)]
                }
                return [Prompt(intro, item.exercise.recordName, kind: .completion),
                        Prompt(quantity, String(localized: "\(item.reps) 次"), kind: .completion)]
            }
        }
        return [prompt(for: cue)]
    }

    private var nextVariant: [String: Int] = [:]

    private func coachingPrompt(_ key: String) -> Prompt? {
        guard let text = TrainingCoach.Catalog.bundled.text(key, language: language) else { return nil }
        return Prompt("coach-" + key, text, kind: .advice)
    }

    func formPrompt(for exercise: ExerciseType) -> Prompt? {
        coach.draw(for: exercise).flatMap { coachingPrompt($0) }
    }

    private func restPrompt(_ stage: RestAdvice, seconds: Int) -> Prompt {
        let key = switch stage {
        case .suggest: "rest\(seconds)"
        case .prepare: "soon"
        case .ready: "ready"
        }
        return coachingPrompt(key) ?? prompt(for: .rest)
    }

    private func variation(_ options: [Prompt]) -> Prompt {
        let key = options[0].clip
        let index = nextVariant[key] ?? Int.random(in: options.indices)
        nextVariant[key] = (index + 1) % options.count
        return options[index]
    }

    func prompt(for cue: LiveWorkoutCue) -> Prompt {
        switch cue {
        case .restAdvice(let stage, let seconds): restPrompt(stage, seconds: seconds)
        case .begin(let exercise): .init("begin-\(exercise.rawValue)", String(localized: "开始。\(exercise.recordName)。"))
        case .exercise(let exercise): .init("exercise-\(exercise.rawValue)", exercise.recordName)
        case .count(let reps): count(reps)
        case .group(let group, let firstRep):
            firstRep.map(count) ?? .init("group-\(group)", String(localized: "第 \(group) 组。"))
        case .plannedSet: .init("plan-set", String(localized: "计划中的一组完成了。"), kind: .completion)
        case .plannedExercise: .init("plan-exercise", String(localized: "这个动作的计划组数全部完成了。"), kind: .completion)
        case .dailyGoal: variation([.init("daily-goal", String(localized: "今天的训练目标完成了！"), kind: .completion),
            Prompt("daily-goal-alt1", String(localized: "达标了！今天的目标完成。"), kind: .completion),
            Prompt("daily-goal-alt2", String(localized: "今天练到目标了，做得好！"), kind: .completion),
            Prompt("daily-goal-alt3", String(localized: "今天的训练目标，拿下了！"), kind: .completion)])
        case .rest60: variation([.init("rest-60-1", String(localized: "休息一分钟了，准备好就开始下一组。")),
            Prompt("rest-60-2", String(localized: "一分钟到了，调整呼吸，再接着练。")),
            Prompt("rest-60-3", String(localized: "已经歇了一分钟，下一组准备好了吗？"))])
        case .rest90: variation([.init("rest-90-1", String(localized: "九十秒了，按自己的节奏继续。")),
            Prompt("rest-90-2", String(localized: "休息一分半了，准备好了就接着练。")),
            Prompt("rest-90-3", String(localized: "歇了九十秒，下一组可以开始了吗？"))])
        case .rest120: variation([.init("rest-120-1", String(localized: "休息两分钟了，准备好就继续训练。")),
            Prompt("rest-120-2", String(localized: "两分钟到了，下一组准备好了吗？")),
            Prompt("rest-120-3", String(localized: "已经歇了两分钟，感觉怎么样？"))])
        case .continueAfterRest: variation([.init("rest-thirty", String(localized: "已休息三十秒，可以继续训练了。")),
            Prompt("rest-thirty-alt1", String(localized: "休息半分钟了，准备好就开始下一组。")),
            Prompt("rest-thirty-alt2", String(localized: "三十秒到了，按自己的节奏接着练。")),
            Prompt("rest-thirty-alt3", String(localized: "已经歇了三十秒，下一组准备好了吗？"))])
        case .rest: variation([.init("rest", String(localized: "这组不错，休息一下。")),
            Prompt("rest-alt1", String(localized: "这组先歇一下。")),
            Prompt("rest-alt2", String(localized: "休息一下，下一组再接上。")),
            Prompt("rest-alt3", String(localized: "这几下记好了，歇会儿。"))])
        case .idle: variation([.init("idle", String(localized: "准备好了，再继续。")),
            Prompt("idle-alt1", String(localized: "休息得怎么样？准备好了就接着练。")),
            Prompt("idle-alt2", String(localized: "下一组，等你准备好。"))])
        case .pause: variation([.init("pause", String(localized: "已暂停。")),
            Prompt("pause-alt1", String(localized: "训练暂停了，按继续就能接上。")),
            Prompt("pause-alt2", String(localized: "已暂停，先歇会儿。"))])
        case .resume: variation([.init("resume", String(localized: "继续。")),
            Prompt("resume-alt1", String(localized: "回来了，继续这一组。")),
            Prompt("resume-alt2", String(localized: "训练恢复，按自己的节奏来。"))])
        case .review: variation([.init("review", String(localized: "看一下手表上的次数。")),
            Prompt("review-alt1", String(localized: "看一眼手表，核对这组次数。")),
            Prompt("review-alt2", String(localized: "这组做了几次？请在手表上确认。"))])
        case .finish(_, let total): .init("finish-\(total)", String(localized: "训练结束，共 \(total) 次。"), kind: .completion)
        }
    }
}

extension ArraySlice where Element == TrainingPromptFactory.Prompt {
    mutating func enqueueLive(_ prompts: [Element]) {
        // Keep the current utterance and milestones, but only one pending count.
        if prompts.contains(where: { $0.kind == .count }) { removeAll { $0.kind == .count } }
        append(contentsOf: prompts)
    }
}
#endif
