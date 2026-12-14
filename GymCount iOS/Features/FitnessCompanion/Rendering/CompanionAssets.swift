import MetalKit
import SwiftUI

enum CompanionAssets {
    // Lazy, one shared renderer per visited character. A hidden companion never starts a load.
    private static let lili = prepare(.lili)
    private static let xinglan = prepare(.xinglan)

    static func load(_ character: CompanionCharacter) async -> CompanionRenderer? {
        switch character {
        case .lili: await lili.value
        case .xinglan: await xinglan.value
        }
    }

    private static func prepare(_ character: CompanionCharacter) -> Task<CompanionRenderer?, Never> {
        Task.detached(priority: .userInitiated) {
            guard let device = MTLCreateSystemDefaultDevice(),
                  let artwork = NSDataAsset(name: character.artworkName)?.data else { return nil }
            do { return try CompanionRenderer(device: device, artwork: artwork, character: character) }
            catch {
                NSLog("Companion 3D initialization failed: %@", error.localizedDescription)
                return nil
            }
        }
    }
}
