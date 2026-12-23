import MetalKit
import SwiftUI

// Keep GPU creation off the main actor. Serializing the first load also lets
// simultaneous requests share one upload of the texture atlas and mipmaps.
actor CompanionAssets {
    private static let shared = CompanionAssets()
    // Keep one warm renderer. Other screens may still own an older one.
    private let recent = NSCache<NSString, CompanionRenderer>()
    private let live = NSMapTable<NSString, CompanionRenderer>(keyOptions: .strongMemory, valueOptions: .weakMemory)

    static func load(_ character: CompanionCharacter) async -> CompanionRenderer? {
        await shared.renderer(for: character)
    }

    private func renderer(for character: CompanionCharacter) -> CompanionRenderer? {
        let key = character.rawValue as NSString
        if let renderer = live.object(forKey: key) {
            recent.setObject(renderer, forKey: "current")
            return renderer
        }
        let source = recent.object(forKey: "current") ?? live.objectEnumerator()?.nextObject() as? CompanionRenderer
        guard let device = source?.device ?? MTLCreateSystemDefaultDevice(),
              let artwork = NSDataAsset(name: character.artworkName)?.data else { return nil }
        do {
            let renderer = try CompanionRenderer(device: device, artwork: artwork, character: character,
                                                 sharingTexturesWith: source)
            live.setObject(renderer, forKey: key)
            recent.setObject(renderer, forKey: "current")
            return renderer
        } catch {
            NSLog("Companion 3D initialization failed: %@", error.localizedDescription)
            return nil
        }
    }
}
