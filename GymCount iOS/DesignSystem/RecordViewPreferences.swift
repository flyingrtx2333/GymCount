import SwiftUI

enum RecordAppearance: String, CaseIterable {
    case system, light, dark
    var title: String { switch self {
        case .system: String(localized: "跟随系统")
        case .light: String(localized: "浅色")
        case .dark: String(localized: "深色")
    } }
    var scheme: ColorScheme? { self == .system ? nil : self == .light ? .light : .dark }
}

// Stored in the app's selected defaults suite, independently of workout data.
struct RecordViewPreferences: Codable {
    var filter: RecordFilter
    var metric: String = ""
    var granularity: String = "automatic"
    var previousFilter: RecordFilter?

    static func decode(_ data: Data, fallback: Self) -> Self {
        guard var value = try? JSONDecoder().decode(Self.self, from: data),
              value.filter.start.timeIntervalSinceReferenceDate.isFinite,
              value.filter.end.timeIntervalSinceReferenceDate.isFinite,
              value.filter.start <= value.filter.end else { return fallback }
        if let previous = value.previousFilter,
           !previous.start.timeIntervalSinceReferenceDate.isFinite || !previous.end.timeIntervalSinceReferenceDate.isFinite || previous.start > previous.end {
            value.previousFilter = nil
        }
        return value
    }
    var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }
}

extension View {
    func recordCanvasSpacing(sidebar: Bool = false, wide: Bool? = nil) -> some View {
        modifier(RecordCanvasSpacing(sidebar: sidebar, wide: wide))
    }
    func recordListStyle() -> some View {
        self.scrollContentBackground(.hidden).background(Studio.background).listSectionSpacing(Studio.spacing)
            .listRowSeparatorTint(Studio.line).tint(Studio.accent)
    }
    func recordSectionStyle() -> some View {
        self.listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: Studio.inset, bottom: 8, trailing: Studio.inset))
    }
}

private struct RecordCanvasSpacing: ViewModifier {
    @Environment(\.horizontalSizeClass) private var widthClass
    var sidebar: Bool
    var wide: Bool?
    func body(content: Content) -> some View {
        let expanded = wide ?? (widthClass == .regular)
        content
            .padding(.horizontal, expanded ? (sidebar ? Studio.wideSidebarInset : Studio.wideInset) - Studio.inset : 0)
            .padding(.top, expanded ? Studio.wideTopInset : 0)
            .background(Studio.background)
    }
}
