import SwiftUI

struct RecordSelectionSheet<Content: View, Actions: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var content: () -> Content
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        NavigationStack {
            ScrollView {
                content()
                    .frame(maxWidth: 440, alignment: .leading)
                    .padding(Studio.inset)
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("record-selection-content")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 12, content: actions)
                    .padding(.horizontal, Studio.inset)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity)
                    .background(Studio.background)
                    .overlay(alignment: .top) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
            }
            .foregroundStyle(Studio.ink)
            .background(Studio.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
            }
        }
        .tint(Studio.accent)
    }
}

struct RecordCompactDialog<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var symbol: String? = nil
    var identifier: String
    var closeIdentifier = "record-dialog-close"
    var busy = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.48)
                .ignoresSafeArea()
                .onTapGesture { if !busy { dismiss() } }
                .accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                panel.fixedSize(horizontal: false, vertical: true)
                ScrollView { panel.frame(maxWidth: .infinity) }
            }
            .padding(Studio.inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationBackground(.clear)
        .interactiveDismissDisabled(busy)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(Studio.Fonts.modalTitle)
                        .foregroundStyle(Studio.accent)
                        .accessibilityHidden(true)
                }
                Text(title).font(Studio.Fonts.modalTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(Studio.Fonts.control)
                        .foregroundStyle(Studio.muted)
                        .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RecordPressStyle())
                .disabled(busy)
                .accessibilityLabel(String(localized: "关闭"))
                .accessibilityIdentifier(closeIdentifier)
                .keyboardShortcut(.cancelAction)
            }
            content()
        }
        .foregroundStyle(Studio.ink)
        .tint(Studio.accent)
        .padding(Studio.inset)
        .frame(maxWidth: 344)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Studio.line, lineWidth: Studio.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .accessibilityAction(.escape) { if !busy { dismiss() } }
    }
}
