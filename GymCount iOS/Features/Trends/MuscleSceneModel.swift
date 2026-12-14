import SwiftUI
import simd
@preconcurrency import SceneKit

enum AnatomyAsset {
    // Load and parse once, off the UI thread. Each view owns its materials and transforms.
    static let surface = UIImage(named: "MuscleSurface")
    static let sculpture = surface == nil ? nil : load("MuscleSculpture")
    static let anatomy = load("MuscleAnatomy")

    private static func load(_ name: String) -> SCNScene? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdc") else { return nil }
        return try? SCNScene(url: url, options: nil)
    }
}

// Each viewport owns its node tree and materials. Cached source scenes stay untouched.
@MainActor
struct MuscleSceneModel {
    let root: SCNNode
    let materials: [String: SCNMaterial]
    let parts: [String: [SCNNode]]

    init?(_ source: SCNScene, atlas: Bool) {
        let root = source.rootNode.clone()
        let regions = Set(MuscleMapRegion.allCases.filter {
            atlas || !MuscleMapRegion.atlasOnly.contains($0)
        }.map(\.rawValue))
        let names = regions.union(["Porcelain", "Shorts", "Bone", "Fascia", "Landmarks", "Neutral0", "Neutral1", "Neutral2"])
        var parts: [String: [SCNNode]] = [:]
        var materials: [String: SCNMaterial] = [:]
        let texture = !atlas ? AnatomyAsset.surface : nil
        root.enumerateChildNodes { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            var parent = node.parent
            while let candidate = parent, !names.contains(candidate.name ?? "") { parent = candidate.parent }
            guard let name = parent?.name else { return }
            let material = materials[name] ?? SCNMaterial()
            if materials[name] == nil {
                if let texture {
                    material.lightingModel = .constant
                    material.multiply.contents = texture
                    material.multiply.magnificationFilter = .linear
                    material.multiply.mipFilter = .linear
                    material.shaderModifiers = [.geometry: MuscleSceneShaders.castGeometry, .fragment: MuscleSceneShaders.castShader]
                    let cloth = name == "Shorts" || name == MuscleMapRegion.gluteusMaximus.rawValue
                    material.setValue(Float(cloth ? 1 : 0), forKey: "cloth")
                } else {
                    material.lightingModel = .physicallyBased
                    material.roughness.contents = 0.72
                }
                materials[name] = material
            }
            geometry.materials = [material]
            node.geometry = geometry
            parts[name, default: []].append(node)
        }
        guard regions.isSubset(of: parts.keys) else { return nil }
        self.root = root
        self.materials = materials
        self.parts = parts
    }
}
