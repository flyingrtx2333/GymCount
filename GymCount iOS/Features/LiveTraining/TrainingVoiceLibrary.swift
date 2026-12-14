#if GYMCOUNT_SYNC
import Foundation

enum MandarinCoachingVoice: String, CaseIterable {
    case original
    case xiaoY = "bufeiyan" // Keep the preference saved by earlier builds.

    static let preferenceKey = "training.live.mandarinVoice"

    var title: String {
        switch self {
        case .original: String(localized: "默认女声")
        case .xiaoY: String(localized: "小Y")
        }
    }

    private var suffix: String { self == .original ? "zh" : "zh-xiaoy" }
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

    static func resolve(_ saved: String?) -> Self {
        guard let saved, let choice = Self(rawValue: saved), available.contains(choice) else { return .original }
        return choice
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
