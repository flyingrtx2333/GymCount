import SwiftUI

struct SettingsRowLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let symbol: String
    var value: String?
    var detail: String?
    var detailID = ""
    var accessory: String? = "chevron.forward"
    var tint: Color?

    var body: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: symbol)
                    .font(Studio.Fonts.body).imageScale(.large).foregroundStyle(tint ?? Studio.accent)
                    .frame(width: 28).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Studio.Fonts.body.weight(.medium)).foregroundStyle(isEnabled ? (tint ?? Studio.ink) : Studio.muted)
                if let detail {
                    Text(detail).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .accessibilityIdentifier(detailID)
                }
                if typeSize.isAccessibilitySize, let value {
                    Text(value).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize, let value {
                Text(value).font(.footnote).foregroundStyle(Studio.muted)
                    .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.trailing)
            }
            if let accessory {
                Image(systemName: accessory).font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
