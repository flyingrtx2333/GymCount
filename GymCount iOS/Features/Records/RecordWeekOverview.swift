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
                    .padding(.vertical, 10)
                    .frame(minHeight: heightClass == .compact ? 112 : 148)
                    .background { studio }
            }
            dates
            Rectangle().fill(Studio.line).frame(height: Studio.hairline)
        }
    }

    private var metrics: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "近7天")).font(.subheadline.weight(.medium))
            RecordNumberText(value: String(localized: "\(week.total) 次"),
                             numberFont: typeSize.isAccessibilitySize ? .title.bold() : .system(size: 50, weight: .bold, design: .rounded),
                             unitFont: .headline)
                .lineLimit(1).minimumScaleFactor(0.54)
                .accessibilityIdentifier("record-week-total")
            HStack(spacing: 5) {
                Image(systemName: "flame").font(.body)
                Text(String(localized: "连续 \(streak) 天"))
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(streak > 0 ? Studio.accent : Studio.muted)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "连续 \(streak) 天"))
            .accessibilityIdentifier("records-streak")
        }
        .foregroundStyle(Studio.ink)
        .padding(.leading, Studio.inset + 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, typeSize.isAccessibilitySize || !companion.isShown ? Studio.inset : 142)
    }

    private var studio: some View {
        GeometryReader { geometry in
            let width = geometry.size.width, height = geometry.size.height
            let size = min(height, width * 0.45)
            ZStack(alignment: .bottomTrailing) {
                Image(decorative: "TrainingRoom")
                    .resizable().scaledToFill()
                    .frame(width: width * 0.80, height: height, alignment: .bottom)
                    .clipped()
                    .mask(LinearGradient(colors: [.clear, .black, .black, .black],
                                         startPoint: .leading, endPoint: .trailing))
                    .overlay(LinearGradient(colors: [Studio.background, .clear, .clear, .clear, .clear],
                                            startPoint: .top, endPoint: .bottom))
                CompanionGreetingModel(character: companion.character, resting: false, request: 0, active: active, activity: .writing)
                    .frame(width: size, height: size)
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
                    VStack(spacing: 2) {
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
        .background(Studio.surface)
    }
}
