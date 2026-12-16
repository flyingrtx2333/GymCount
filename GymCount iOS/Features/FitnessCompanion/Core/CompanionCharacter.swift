import Foundation

enum CompanionCharacter: String, CaseIterable, Sendable {
    case xinglan, feiyu

    static let selectionKey = "training.companion.character"
    static let defaultCharacter = CompanionCharacter.xinglan

    static func migrateSelection(in defaults: UserDefaults) {
        guard defaults.string(forKey: selectionKey) == "lili" else { return }
        defaults.set(defaultCharacter.rawValue, forKey: selectionKey)
    }

    // Both characters use the same head, eye and neck rig.
    var artworkName: String { "StarCompanion-model" }

    #if os(macOS)
    // The command line checks run with the repository as working directory.
    func sourceArtwork() throws -> Data {
        return try Data(contentsOf: URL(fileURLWithPath: "GymCount iOS/TrainingArtwork.xcassets")
            .appendingPathComponent(artworkName + ".dataset").appendingPathComponent("Xinglan.bin"))
    }
    #endif

    var assetPrefix: String {
        switch self {
        case .xinglan: "StarCompanion"
        case .feiyu: "FeiyuCompanion"
        }
    }
}
