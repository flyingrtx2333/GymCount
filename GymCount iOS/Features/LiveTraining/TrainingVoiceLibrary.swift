#if GYMCOUNT_SYNC
import SwiftUI

enum MandarinCoachingVoice: String, CaseIterable {
    case original
    case xiaoY = "bufeiyan" // Keep the preference saved by earlier builds.
    case feiyu

    static let followKey = "training.live.followCompanionVoice"
    static let preferenceKey = "training.live.mandarinVoice"

    var title: String {
        switch self {
        case .original: String(localized: "默认女声")
        case .xiaoY: String(localized: "小Y")
        case .feiyu: CompanionCharacter.feiyu.name()
        }
    }

    private var suffix: String {
        switch self {
        case .original: "zh"
        case .xiaoY: "zh-xiaoy"
        case .feiyu: "zh-feiyu"
        }
    }
    var resource: String { "TrainingAudio-" + suffix }
    var coachingResource: String { "TrainingCoach-" + suffix }

    // Use one voice for counts, form cues and rest reminders in training and preview.
    func recordings() throws -> [String: Data] {
        var bank = try TrainingVoice.loadRecordings(named: resource)
        if let coaching = try? TrainingVoice.loadRecordings(named: coachingResource) {
            bank.merge(coaching) { original, _ in original }
        }
        return bank
    }

    static let available = allCases.filter { Bundle.main.url(forResource: $0.resource, withExtension: "json") != nil }

    static func current(in defaults: UserDefaults) -> Self {
        let visible = defaults.object(forKey: "training.companion.visible") as? Bool ?? true
        let follows = defaults.object(forKey: followKey) as? Bool ?? true
        let role = defaults.string(forKey: CompanionCharacter.selectionKey).flatMap(CompanionCharacter.init(rawValue:))
        return resolve(defaults.string(forKey: preferenceKey),
                       following: visible && follows ? (role ?? .defaultCharacter) : nil)
    }

    static func resolve(_ saved: String?, following role: CompanionCharacter? = nil) -> Self {
        if let role {
            let voice: Self = role == .feiyu ? .feiyu : .xiaoY
            if available.contains(voice) { return voice }
        }
        guard let saved, let choice = Self(rawValue: saved), available.contains(choice) else { return .original }
        return choice
    }
}

// A fixed selection remains intact when the companion is hidden or shown again.
struct MandarinVoicePreference: DynamicProperty {
    @AppStorage(MandarinCoachingVoice.preferenceKey) var manual = MandarinCoachingVoice.original.rawValue
    @AppStorage(MandarinCoachingVoice.followKey) var follows = true
    var companion = CompanionPreferences()

    var automatic: Bool { companion.isShown && follows }
    var voice: MandarinCoachingVoice {
        .resolve(manual, following: automatic ? companion.character : nil)
    }
}

extension TrainingVoice {
    nonisolated static func loadRecordings(named resource: String) throws -> [String: Data] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([String: Data].self, from: Data(contentsOf: url))
    }

}
#endif
