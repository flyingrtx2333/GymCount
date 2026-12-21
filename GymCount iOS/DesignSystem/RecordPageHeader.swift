import SwiftUI

// Root pages share action alignment and accessibility layout.
// Only constrained widths and accessibility text sizes add a second row.
struct RecordPageHeader<Actions: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let identifier: String
    private let titleFont: Font
    private let actions: Actions

    init(title: String, identifier: String, titleFont: Font = Studio.Fonts.title, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.identifier = identifier
        self.titleFont = titleFont
        self.actions = actions()
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        heading.fixedSize()
                        Spacer(minLength: 8)
                        actions.fixedSize()
                    }
                    stacked
                }
            }
        }.frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Studio.inset).background(Studio.background)
            .font(Studio.Fonts.control).foregroundStyle(Studio.ink).buttonStyle(RecordPressStyle())
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            actions.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var heading: some View {
        Text(title).font(titleFont)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: Studio.controlHeight, alignment: .leading)
            .accessibilityAddTraits(.isHeader).accessibilityIdentifier(identifier)
    }
}
