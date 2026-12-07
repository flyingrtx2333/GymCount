import SwiftUI

struct RecordDateRequest: Identifiable {
    let id = UUID()
    let singleDay: Bool
    let start: Date
    let end: Date
}

struct RecordDateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var typeSize
    let singleDay: Bool
    let apply: (Date, Date) -> Void
    @State var start: Date
    @State var end: Date
    @State private var visibleMonth: Date?
    @State private var choosingEnd = false

    private var today: Date { calendar.startOfDay(for: Date()) }
    private var month: DateInterval {
        calendar.dateInterval(of: .month, for: visibleMonth ?? min(start, today))!
    }
    private var dayLabels: [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(names[offset...] + names[..<offset])
    }
    private var startDay: Date { min(calendar.startOfDay(for: start), today) }
    private var endDay: Date { singleDay ? startDay : max(startDay, min(calendar.startOfDay(for: end), today)) }
    private var rangeTitle: String {
        let first = startDay.formatted(date: .abbreviated, time: .omitted)
        guard startDay != endDay else { return first }
        return first + " – " + endDay.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        RecordSelectionSheet(title: singleDay ? String(localized: "选择日期") : String(localized: "日期范围")) {
            VStack(alignment: .leading, spacing: 12) {
                if !singleDay {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rangeTitle)
                            .font(Studio.Fonts.section).foregroundStyle(Studio.accent)
                            .accessibilityIdentifier("record-date-range-preview")
                        if choosingEnd {
                            Text(String(localized: "选择结束日期"))
                                .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                }
                calendarGrid
            }
        } actions: {
            Spacer()
            Button(String(localized: "完成")) { apply(startDay, singleDay ? startDay : endDay); dismiss() }
                .buttonStyle(StudioPrimaryButton())
                .accessibilityIdentifier("record-date-apply")
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(460), .large])
        .presentationDragIndicator(.visible)
    }

    private var calendarGrid: some View {
        let gap = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: month.start)?.count ?? 0
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: 7)
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                Text(month.start, format: .dateTime.month(.wide).year())
                    .font(Studio.Fonts.section).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("record-calendar-month")
                Spacer(minLength: 4)
                monthButton(-1, symbol: "chevron.backward", label: String(localized: "上个月"))
                monthButton(1, symbol: "chevron.forward", label: String(localized: "下个月"))
                    .disabled(month.end > today)
            }
            LazyVGrid(columns: columns, spacing: 1) {
                ForEach(dayLabels.indices, id: \.self) { index in
                    Text(dayLabels[index]).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(gap + days), id: \.self) { index in
                    if index < gap {
                        Color.clear.frame(height: Studio.controlHeight).accessibilityHidden(true)
                    } else if let date = calendar.date(byAdding: .day, value: index - gap, to: month.start) {
                        dayButton(date)
                    }
                }
            }
        }
    }

    private func monthButton(_ offset: Int, symbol: String, label: String) -> some View {
        Button {
            visibleMonth = calendar.date(byAdding: .month, value: offset, to: month.start)
        } label: {
            Image(systemName: symbol)
                .font(Studio.Fonts.control)
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(label)
    }

    private func dayButton(_ date: Date) -> some View {
        let selected = date >= startDay && date <= endDay
        let boundary = date == startDay || date == endDay
        return Button { select(date) } label: {
            Text(calendar.component(.day, from: date), format: .number.grouping(.never))
                .font(Studio.Fonts.body.monospacedDigit().weight(boundary ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(boundary ? Studio.onAccent : Studio.ink)
                .frame(maxWidth: .infinity, minHeight: Studio.controlHeight)
                .background {
                    if boundary {
                        RoundedRectangle(cornerRadius: Studio.controlRadius).fill(Studio.accent)
                    } else if selected {
                        Rectangle().fill(Studio.accent.opacity(0.16))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .disabled(date > today)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).year().month(.wide).day()))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("record-calendar-day-\(calendar.component(.day, from: date))")
    }

    private func select(_ date: Date) {
        if singleDay || !choosingEnd {
            start = date
            end = date
        } else {
            let first = startDay
            start = min(first, date)
            end = max(first, date)
        }
        choosingEnd = !singleDay && !choosingEnd
    }
}
