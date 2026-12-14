import SwiftUI

func recordDate(_ date: Date) -> String {
    date.formatted(Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: Date())
        ? .dateTime.month().day().weekday() : .dateTime.year().month().day())
}

func recordChartDateFormat(first: Date?, last: Date?) -> Date.FormatStyle {
    guard let first, let last else { return .dateTime.month(.twoDigits).day(.twoDigits) }
    let calendar = Calendar.current
    let firstYear = calendar.component(.year, from: first)
    let showYear = firstYear != calendar.component(.year, from: last) || firstYear != calendar.component(.year, from: Date())
    guard showYear else { return .dateTime.month(.twoDigits).day(.twoDigits) }
    if last.timeIntervalSince(first) > 180 * 86400 { return .dateTime.year(.twoDigits).month(.twoDigits) }
    return .dateTime.year(.twoDigits).month(.twoDigits).day(.twoDigits)
}
