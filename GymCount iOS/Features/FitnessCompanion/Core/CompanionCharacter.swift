import Foundation

enum CompanionCharacter: String, CaseIterable, Sendable {
    case lili, xinglan

    var artworkName: String { self == .xinglan ? "StarCompanion-model" : "CompanionStudio-expressions" }

    #if os(macOS)
    // The command line checks run with the repository as working directory.
    func sourceArtwork() throws -> Data {
        let file = self == .xinglan ? "Xinglan.bin" : "expressions.png"
        return try Data(contentsOf: URL(fileURLWithPath: "GymCount iOS/TrainingArtwork.xcassets")
            .appendingPathComponent(artworkName + ".dataset").appendingPathComponent(file))
    }
    #endif

    var assetPrefix: String {
        switch self {
        case .lili: "TrainingCompanion"
        case .xinglan: "StarCompanion"
        }
    }
}
