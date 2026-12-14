import SwiftUI

struct RecordSectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(Studio.Fonts.section).foregroundStyle(Studio.ink)
            .textCase(nil).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

// A missing local measurement should not dominate a populated page.
struct RecordInlineState: View {
    let title: String
    let systemImage: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).font(Studio.Fonts.body).accessibilityHidden(true)
            Text(title).font(Studio.Fonts.body).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(Studio.muted)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}

struct RecordMetric: View {
    let title: String
    let value: String
    var labelFont: Font = Studio.Fonts.caption
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(labelFont).foregroundStyle(Studio.muted)
            RecordNumberText(value: value).foregroundStyle(Studio.ink)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}

// Keep localized values intact while giving numerals and units different emphasis.
struct RecordNumberText: View {
    let value: String
    var numberFont: Font = Studio.Fonts.metric
    var unitFont: Font = Studio.Fonts.caption

    private var attributed: AttributedString {
        var text = AttributedString(value)
        text.font = unitFont
        for index in text.characters.indices {
            let character = text.characters[index]
            if character.isNumber || ".,:٫٬".contains(character) {
                let next = text.characters.index(after: index)
                text[index..<next].font = numberFont
            }
        }
        return text
    }
    var body: some View { Text(attributed).monospacedDigit() }
}
