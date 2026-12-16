import MetalKit
import SwiftUI

// Keep GPU creation off the main actor. Serializing the first load also lets
// simultaneous requests share one upload of the texture atlas and mipmaps.
actor CompanionAssets {
    private static let shared = CompanionAssets()
    private var renderers: [CompanionCharacter: CompanionRenderer] = [:]

    static func load(_ character: CompanionCharacter) async -> CompanionRenderer? {
        await shared.renderer(for: character)
    }

    private func renderer(for character: CompanionCharacter) -> CompanionRenderer? {
        if let renderer = renderers[character] { return renderer }
        let source = renderers.values.first { $0.character.artworkName == character.artworkName }
        guard let device = source?.device ?? MTLCreateSystemDefaultDevice(),
              let artwork = NSDataAsset(name: character.artworkName)?.data else { return nil }
        do {
            let renderer = try CompanionRenderer(device: device, artwork: artwork, character: character,
                                                 sharingTexturesWith: source)
            renderers[character] = renderer
            return renderer
        } catch {
            NSLog("Companion 3D initialization failed: %@", error.localizedDescription)
            return nil
        }
    }
}
