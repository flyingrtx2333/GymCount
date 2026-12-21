import SwiftUI

struct RecordWeek {
    struct Day: Identifiable {
        let id: Date
        let reps: Int
    }

    let days: [Day]
    var total: Int { days.reduce(0) { $0 + $1.reps } }

    init(history: [PhoneTrainingSession], now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let dates = (-6...0).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map(calendar.startOfDay(for:))
        }
        let start = dates.first ?? today
        var counts: [Date: Int] = [:]
        for item in history where (start...now).contains(item.startTime) {
            counts[calendar.startOfDay(for: item.startTime), default: 0] += max(0, item.totalReps)
        }
        days = dates.map { Day(id: $0, reps: counts[$0, default: 0]) }
    }
}

struct RecordWeekOverview: View {
    var companion = CompanionPreferences()
    let week: RecordWeek
    let streak: Int
    let best: (ExerciseType, RecordBest)?
    let compact: Bool
    let active: Bool
    let select: (Date) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass

    var body: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize || !companion.isShown {
                metrics.padding(.vertical, 8)
            } else {
                metrics
                    .padding(.vertical, compact ? 4 : 10)
                    .frame(minHeight: heightClass == .compact ? 120 : (compact ? 142 : 178))
                    .background { studio }
            }
            dates
        }
    }

    private var feedback: String? {
        guard companion.isShown, let today = week.days.last, today.reps > 0 else { return nil }
        let lively = companion.character == .feiyu
        if let (exercise, award) = best {
            switch award {
            case .weight:
                return lively ? String(localized: "\(exercise.recordName)又加重了，漂亮！")
                    : String(localized: "今天的\(exercise.recordName)，重量创新高了。")
            case .repetitions:
                return lively ? String(localized: "\(exercise.recordName)单组破纪录啦！")
                    : String(localized: "\(exercise.recordName)单组次数创新高了。")
            }
        }
        return lively ? String(localized: "今天又练了，击个掌！") : String(localized: "今天的训练，已经记下啦。")
    }

    private var metrics: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "近7天")).font(.subheadline.weight(.medium))
            RecordNumberText(value: String(localized: "\(week.total) 次"),
                             numberFont: typeSize.isAccessibilitySize ? .title.bold() : .system(size: compact ? 40 : 50, weight: .bold, design: .rounded),
                             unitFont: .headline)
                .lineLimit(1).minimumScaleFactor(0.54)
                .accessibilityIdentifier("record-week-total")
            let days = Text(String(localized: "训练 \(week.days.filter { $0.reps > 0 }.count) 天"))
            let run = HStack(spacing: 4) {
                Image(systemName: "flame").foregroundStyle(streak > 0 ? Studio.accent : Studio.muted)
                Text(String(localized: "连续 \(streak) 天"))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "连续 \(streak) 天"))
            .accessibilityIdentifier("records-streak")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) {
                    days
                    Studio.muted.opacity(0.35).frame(width: Studio.hairline, height: 13)
                    run
                }.fixedSize()
                VStack(alignment: .leading, spacing: 4) { days; run }
            }.font(.footnote.weight(.medium))
            if let feedback {
                Text(feedback).font(.footnote.weight(.medium))
                    .foregroundStyle(Studio.accent).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)
                    .accessibilityIdentifier("record-week-feedback")
            }
        }
        .foregroundStyle(Studio.ink)
        .padding(.leading, Studio.inset + 4)
        .padding(.trailing, typeSize.isAccessibilitySize || !companion.isShown ? Studio.inset : 158)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var studio: some View {
        GeometryReader { geometry in
            let width = geometry.size.width, height = geometry.size.height
            let size = min(height * 1.08, width * 0.53)
            ZStack(alignment: .bottomTrailing) {
                Image(decorative: "RecordStudio")
                    .resizable().scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .overlay(LinearGradient(stops: [.init(color: Studio.background, location: 0),
                                                    .init(color: Studio.background.opacity(0.91), location: 0.40),
                                                    .init(color: .clear, location: 0.64)],
                                            startPoint: .leading, endPoint: .trailing))
                    .overlay(LinearGradient(stops: [.init(color: Studio.background, location: 0),
                                                    .init(color: .clear, location: 0.27),
                                                    .init(color: .clear, location: 0.74),
                                                    .init(color: Studio.background, location: 1)],
                                            startPoint: .top, endPoint: .bottom))
                CompanionGreetingModel(character: companion.character, resting: false, request: 0, active: active, activity: .writing)
                    .frame(width: size, height: size)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: UnitPoint(x: 0.5, y: 0.87), endPoint: .bottom))
            }
            .frame(width: width, height: height, alignment: .bottomTrailing)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var dates: some View {
        let columns = typeSize.isAccessibilitySize ? 4 : 7
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 4) {
            ForEach(week.days) { day in
                let today = day.id == week.days.last?.id
                Button { select(day.id) } label: {
                    VStack(spacing: 3) {
                        Text(day.id.formatted(.dateTime.weekday(.narrow)))
                            .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        Text(verbatim: Calendar.current.component(.day, from: day.id).formatted())
                            .font(.body.monospacedDigit())
                            .foregroundStyle(today ? Studio.onAccent : Studio.ink)
                            .frame(minWidth: 34, minHeight: 34)
                            .padding(typeSize.isAccessibilitySize ? 8 : 0)
                            .background { if today { Circle().fill(Studio.accent) } }
                        Circle().fill(Studio.accent).frame(width: 5, height: 5)
                            .opacity(day.reps > 0 ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.id.formatted(.dateTime.year().month().day().weekday()))
                .accessibilityValue(String(localized: "\(day.reps) 次"))
                .accessibilityIdentifier(today ? "record-week-today" : "record-week-day")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, compact ? 1 : 3)
    }
}
