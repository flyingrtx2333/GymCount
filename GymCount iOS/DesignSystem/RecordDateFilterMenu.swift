import SwiftUI

struct RecordDateFilterMenu: View {
    @Binding var filter: RecordFilter
    var expand = false
    let openCustom: () -> Void

    var body: some View {
        Menu {
            Picker(String(localized: "日期范围"), selection: $filter.period) {
                ForEach([RecordFilter.Period.week, .month, .quarter, .all], id: \.self) { period in
                    Text(period.title).tag(period)
                }
                if filter.period == .custom { Text(filter.rangeTitle).tag(RecordFilter.Period.custom) }
            }
            Button(String(localized: "自定义日期"), action: openCustom)
        } label: {
            RecordFilterLabel(title: filter.period.title, font: .subheadline.weight(.medium))
                .frame(maxWidth: expand ? .infinity : nil, alignment: .leading)
        }
    }
}
