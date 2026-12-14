import SwiftUI
import simd
@preconcurrency import SceneKit

@MainActor
enum MuscleSceneLighting {
    static func install(in scene: SCNScene) {
        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, _ tint: UInt32, at position: SCNVector3) {
            let node = SCNNode()
            let light = SCNLight()
            light.type = type
            light.intensity = intensity
            light.color = Studio.uiColor(tint)
            node.light = light
            node.position = position
            if type == .directional { node.look(at: SCNVector3Zero) }
            scene.rootNode.addChildNode(node)
        }
        // Broad warm key, softer cool fill and a warm edge on the matte silhouette.
        light(.ambient, 350, 0xFFF9F4, at: SCNVector3Zero)
        light(.directional, 850, 0xFFFAF5, at: SCNVector3(-2.6, 3.8, 3.8))
        light(.directional, 310, 0xE6E9F5, at: SCNVector3(3.2, 1.3, 1.8))
        light(.directional, 740, 0xFFE2C8, at: SCNVector3(1.6, 2.4, -3.1))
        light(.directional, 400, 0xFAF3EE, at: SCNVector3(-2.4, 1.4, -2.6))
    }

    static func footprint() -> SCNNode {
        let size = CGSize(width: 224, height: 224)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            let center = CGPoint(x: 112, y: 112)
            let ink = UIColor(white: 0, alpha: 0.26)
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                         colors: [ink.cgColor, ink.withAlphaComponent(0).cgColor] as CFArray,
                                         locations: [0, 1]) {
                ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                       endCenter: center, endRadius: 96, options: [])
            }
        }
        let plane = SCNPlane(width: 1.29, height: 0.79)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.writesToDepthBuffer = false
        plane.materials = [material]
        let floor = SCNNode(geometry: plane)
        floor.position.y = -1.002
        floor.eulerAngles.x = -.pi / 2
        floor.renderingOrder = -1
        return floor
    }

}
