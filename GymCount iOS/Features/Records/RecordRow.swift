import SwiftUI

extension RecordBest {
    var title: String {
        switch self {
        case .weight: String(localized: "重量新高")
        case .repetitions: String(localized: "单组新高")
        }
    }
}

struct RecordDayHeading: View {
    let day: HistoryDay
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let recent = Calendar.current.isDateInToday(day.id) || Calendar.current.isDateInYesterday(day.id)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            if recent {
                Text(Calendar.current.isDateInToday(day.id) ? String(localized: "今天") : String(localized: "昨天")).font(Studio.Fonts.modalTitle.bold())
                Text(day.id.formatted(.dateTime.month().day())).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
            } else {
                Text(recordDate(day.id)).font(.body.weight(.semibold)).foregroundStyle(Studio.ink)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
            RecordNumberText(value: String(localized: "\(day.reps) 次"), numberFont: Studio.Fonts.modalTitle.bold(),
                             unitFont: Studio.Fonts.body)
        }
        .foregroundStyle(Studio.ink)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("history-day-total")
    }
}

private struct RecordRowValues {
    let exercises: [ExerciseType]
    let count: String
    let metadata: String
    let duration: String?
    let best: RecordBest?
    let spokenLabel: String

    init(item: PhoneTrainingSession, filter: RecordFilter, awards: [ExerciseType: RecordBest]) {
        let matches = item.exercises.filter(filter.matchesExercise)
        exercises = matches
        best = matches.count == 1 ? matches.first.flatMap { awards[$0] } : nil
        count = String(localized: "\(filter.reps(item)) 次")
        let time = item.startTime.formatted(date: .omitted, time: .shortened)
        var fields = [time]
        let measured = item.measuredSets.filter { filter.matchesExercise($0.exercise) && $0.reps > 0 }
        let setCount: Int
        if let report = item.workoutReport, item.reportMatchesCorrection {
            setCount = report.sets.filter { filter.matchesExercise($0.exercise) && $0.totalReps > 0 }.count
        } else {
            setCount = measured.count
        }
        if setCount > 0 { fields.append(String(localized: "\(setCount) 组")) }
        if item.hasKnownWeight, matches.contains(where: { $0.equipment != .bodyweight }) {
            let weight = filter.weight(item)
            let load = String(localized: "\(weight.formatted()) 公斤")
            let uniform = setCount > 0 && measured.count == setCount && measured.allSatisfy { $0.weight == weight }
            fields.append(uniform ? load : String(localized: "最高 \(load)"))
        }
        metadata = fields.joined(separator: " · ")
        duration = filter.activeDuration(item).map {
            Duration.seconds($0.rounded()).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        }
        let note = (item.note ?? "").isEmpty ? nil : String(localized: "有备注")
        spokenLabel = (matches.map(\.recordName) + [count, metadata, duration, best?.title, note].compactMap { $0 }).joined(separator: ", ")
    }
}

struct RecordRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: PhoneTrainingSession
    let filter: RecordFilter
    let awards: [ExerciseType: RecordBest]
    let compact: Bool

    var body: some View {
        let values = RecordRowValues(item: item, filter: filter, awards: awards)
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 6))
        layout {
            HStack(spacing: 9) {
                HStack(spacing: -12) {
                    ForEach(values.exercises.prefix(2), id: \.self) { exercise in
                        RecordExerciseIcon(exercise: exercise, size: values.exercises.count > 1 ? 40 : (stacked ? 44 : (compact ? 60 : 78)))
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    let title = Text(values.exercises.map(\.recordName).joined(separator: " · ")).font(.body.weight(.semibold)).foregroundStyle(Studio.ink)
                    if let best = values.best {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { title; badge(best) }.fixedSize()
                            VStack(alignment: .leading, spacing: 3) { title; badge(best) }
                        }
                    } else {
                        title
                    }
                    Text(values.metadata).monospacedDigit()
                    if values.duration != nil || !(item.note ?? "").isEmpty {
                        HStack(spacing: 5) {
                            if let duration = values.duration {
                                Image(systemName: "clock")
                                Text(duration).monospacedDigit()
                            }
                            if !(item.note ?? "").isEmpty { Image(systemName: "text.alignleft") }
                        }
                    }
                }
                .font(.footnote).foregroundStyle(Studio.muted)
                .fixedSize(horizontal: false, vertical: true)
            }
            if !stacked { Spacer(minLength: 0) }
            RecordNumberText(value: values.count, numberFont: .title2.bold(), unitFont: Studio.Fonts.body)
                .fixedSize(horizontal: !stacked, vertical: true)
        }
        .padding(.vertical, compact ? 5 : 7).frame(minHeight: compact ? 72 : 88).foregroundStyle(Studio.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.spokenLabel)
    }

    private func badge(_ best: RecordBest) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "trophy")
            Text(best.title)
        }.font(Studio.Fonts.control).foregroundStyle(Studio.accent)
    }
}
