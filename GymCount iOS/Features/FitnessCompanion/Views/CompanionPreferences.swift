import SwiftUI

// Use the app's environment store, including isolated UI-test suites. Hiding a
// companion keeps the choice, so showing it again restores the same character.
struct CompanionPreferences: DynamicProperty {
    @AppStorage("training.companion.character") var character = CompanionCharacter.lili
    @AppStorage("training.companion.visible") var isShown = true
}

extension CompanionCharacter {
    func name(in bundle: Bundle = .main) -> String {
        switch self {
        case .lili: String(localized: "栗栗", bundle: bundle)
        case .xinglan: String(localized: "星澜", bundle: bundle)
        }
    }

    func previewTitle(in bundle: Bundle = .main) -> String {
        switch self {
        case .lili: String(localized: "预览栗栗", bundle: bundle)
        case .xinglan: String(localized: "预览星澜", bundle: bundle)
        }
    }
}
