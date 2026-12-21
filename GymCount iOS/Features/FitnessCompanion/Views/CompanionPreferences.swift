import SwiftUI

// Use the app's environment store, including isolated UI-test suites. Hiding a
// companion keeps the choice, so showing it again restores the same character.
struct CompanionPreferences: DynamicProperty {
    @AppStorage(CompanionCharacter.selectionKey) var character = CompanionCharacter.defaultCharacter
    @AppStorage("training.companion.visible") var isShown = true
}

extension CompanionCharacter {
    func name(in bundle: Bundle = .main) -> String {
        switch self {
        case .xinglan: String(localized: "星澜", bundle: bundle)
        case .feiyu: String(localized: "绯羽", bundle: bundle)
        }
    }

    func previewTitle(in bundle: Bundle = .main) -> String {
        switch self {
        case .xinglan: String(localized: "预览星澜", bundle: bundle)
        case .feiyu: String(localized: "预览绯羽", bundle: bundle)
        }
    }

    func highFiveTitle(in bundle: Bundle) -> String {
        String(format: String(localized: "和%@击掌", bundle: bundle), name(in: bundle))
    }

    var greetingHint: LocalizedStringKey {
        switch self {
        case .xinglan: "和星澜打个招呼"
        case .feiyu: "和绯羽打个招呼"
        }
    }

    var cheerHint: LocalizedStringKey {
        switch self {
        case .xinglan: "点一下，让星澜给你打气"
        case .feiyu: "点一下，让绯羽给你打气"
        }
    }
}
