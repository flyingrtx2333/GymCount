import SwiftUI
import simd
@preconcurrency import SceneKit

struct MuscleCameraTarget: Equatable {
    var back = false
    var revision = 0
}

struct MuscleAnatomyView: UIViewRepresentable {
    let activity: RecordMuscleActivity
    let selected: MuscleMapRegion?
    let isolated: Bool
    let target: MuscleCameraTarget
    let reduceMotion: Bool
    let pick: (MuscleMapRegion?) -> Void
    let didTurn: (Bool) -> Void
    let unavailable: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.recordPalette) private var palette

    func makeUIView(context: Context) -> MuscleSceneView {
        let view = MuscleSceneView(frame: .zero, options: nil)
        view.loadModel(onFailure: unavailable)
        return view
    }

    func updateUIView(_ view: MuscleSceneView, context: Context) {
        view.pick = pick
        view.didTurn = didTurn
        view.update(regions: activity.regions, maximum: activity.maximum, selection: selected, isolated: isolated,
                    colors: palette.colors(dark: scheme == .dark), dark: scheme == .dark)
        view.apply(target, animated: !reduceMotion)
    }
}

private enum AnatomyAsset {
    // Load and parse once, off the UI thread. Each view owns its materials and transforms.
    static let scene: SCNScene? = {
        guard let url = Bundle.main.url(forResource: "MuscleAnatomy", withExtension: "usdc") else { return nil }
        return try? SCNScene(url: url, options: nil)
    }()
}

final class MuscleSceneView: SCNView, UIGestureRecognizerDelegate {
    var pick: ((MuscleMapRegion?) -> Void)?
    var didTurn: ((Bool) -> Void)?

    private let bodyNode = SCNNode()
    private let cameraNode = SCNNode()
    private lazy var floorNode = Self.footprint()
    private var framedRegion: MuscleMapRegion?
    private var inspectedSize = SIMD3<Float>.zero
    private var lastViewport = CGSize.zero
    private var materials: [String: SCNMaterial] = [:]
    private var surfaces: [String: [SCNNode]] = [:]
    private var isolated = false
    private var displayedRegions: [MuscleMapRegion: Double] = [:]
    private var maximum: Double = 0
    private var selection: MuscleMapRegion?
    private var colors = RecordPalette.platinum.colors(dark: false)
    private var dark = false
    private var cameraRevision = 0
    private var yaw: Float = 0.20
    private var pitch: Float = 0
    private var zoom: Float = 1

    private lazy var orbit = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))

    func loadModel(onFailure: @escaping () -> Void) {
        backgroundColor = .clear
        isOpaque = false
        rendersContinuously = false
        isPlaying = false
        antialiasingMode = .multisampling4X
        let scene = SCNScene()
        self.scene = scene
        scene.rootNode.addChildNode(bodyNode)
        scene.rootNode.addChildNode(floorNode)

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 26
        cameraNode.camera?.projectionDirection = .vertical
        cameraNode.camera?.screenSpaceAmbientOcclusionIntensity = 0.68
        cameraNode.camera?.screenSpaceAmbientOcclusionRadius = 0.035
        cameraNode.camera?.screenSpaceAmbientOcclusionBias = 0.0035
        cameraNode.camera?.screenSpaceAmbientOcclusionDepthThreshold = 0.06
        cameraNode.camera?.zNear = 0.1
        cameraNode.camera?.zFar = 15
        scene.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode
        setPose()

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
        light(.ambient, 265, 0xE5EEF9, at: SCNVector3Zero)
        light(.directional, 850, 0xFFF5E9, at: SCNVector3(-2.8, 3.6, 3.6))
        light(.directional, 185, 0xBFDAEF, at: SCNVector3(3, 0.8, 1.2))
        light(.directional, 410, 0xD1E5F2, at: SCNVector3(1.8, 1.6, -2.8))

        orbit.maximumNumberOfTouches = 1
        orbit.delegate = self
        addGestureRecognizer(orbit)
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))

        isAccessibilityElement = false
        accessibilityIdentifier = "trend-muscle-model"
        accessibilityLabel = String(localized: "三维肌群模型")
        accessibilityTraits = .adjustable
        accessibilityCustomActions = MuscleMapRegion.allCases.map { region in
            UIAccessibilityCustomAction(name: region.title) { [weak self] _ in
                guard let self else { return false }
                self.snap(back: region.facesBack, animated: !UIAccessibility.isReduceMotionEnabled)
                self.didTurn?(region.facesBack)
                self.pick?(region)
                return true
            }
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let source = AnatomyAsset.scene
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard let source, self.attach(source) else { onFailure(); return }
                self.recolor()
                self.isAccessibilityElement = true
            }
        }
    }

    // A soft contact shadow and a broken orbit line anchor the feet as the body turns.
    private static func footprint() -> SCNNode {
        let size = CGSize(width: 192, height: 192)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            let center = CGPoint(x: 96, y: 96)
            let ink = UIColor(white: 0, alpha: 0.25)
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                         colors: [ink.cgColor, ink.withAlphaComponent(0).cgColor] as CFArray,
                                         locations: [0, 1]) {
                ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 4,
                                       endCenter: center, endRadius: 87, options: [])
            }
            ctx.setStrokeColor(UIColor(white: 0.52, alpha: 0.48).cgColor)
            ctx.setLineWidth(1)
            for start in [0.1, Double.pi + 0.1] {
                ctx.addArc(center: center, radius: 91, startAngle: start, endAngle: start + 2.78, clockwise: false)
                ctx.strokePath()
            }
        }
        let plane = SCNPlane(width: 1.02, height: 0.76)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.writesToDepthBuffer = false
        plane.materials = [material]
        let floor = SCNNode(geometry: plane)
        floor.position.y = -1.007
        floor.eulerAngles.x = -.pi / 2
        floor.renderingOrder = -1
        return floor
    }

    private static let supports = ["Bone", "Fascia", "Landmarks", "Neutral0", "Neutral1", "Neutral2"]

    private func attach(_ source: SCNScene) -> Bool {
        let root = source.rootNode.clone()
        let names = Set(MuscleMapRegion.allCases.map(\.rawValue) + Self.supports)
        root.enumerateChildNodes { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            var parent = node.parent
            while let candidate = parent, !names.contains(candidate.name ?? "") { parent = candidate.parent }
            guard let name = parent?.name else { return }
            let material = self.materials[name] ?? SCNMaterial()
            material.lightingModel = .blinn
            material.shininess = 0.22
            material.specular.contents = UIColor(white: 0.10, alpha: 1)
            self.materials[name] = material
            geometry.materials = [material]
            node.geometry = geometry
            self.surfaces[name, default: []].append(node)
        }
        guard Set(materials.keys) == names else { return false }
        bodyNode.addChildNode(root)
        return true
    }

    func update(regions: [MuscleMapRegion: Double], maximum: Double, selection: MuscleMapRegion?, isolated: Bool,
                colors: RecordPalette.Colors, dark: Bool) {
        guard displayedRegions != regions || self.selection != selection || self.maximum != maximum ||
                self.isolated != isolated || self.colors.accent != colors.accent ||
                self.colors.background != colors.background || self.dark != dark else { return }
        displayedRegions = regions
        self.maximum = maximum
        self.selection = selection
        self.isolated = isolated
        self.colors = colors
        self.dark = dark
        recolor()
    }

    private func recolor() {
        let neutral: UInt32 = dark ? 0x697984 : 0x7D8A91
        let support: [String: UInt32] = [
            "Neutral0": neutral, "Neutral1": Self.mix(neutral, 0x294250, 0.12),
            "Neutral2": Self.mix(neutral, 0xABB8BD, 0.10),
            "Landmarks": dark ? 0x616E79 : 0x869097,
            "Fascia": dark ? 0x47555F : 0x6A7781, "Bone": dark ? 0x495661 : 0x62717A
        ]
        let amber = Self.mix(0xE99D49, colors.accent, 0.36)
        for (name, material) in materials {
            let region = MuscleMapRegion(rawValue: name)
            let focused = region != nil && region == selection
            let color: UInt32
            if let region, let amount = displayedRegions[region] {
                let fraction = maximum > 0 ? sqrt(min(1, max(0, amount) / maximum)) : 0.5
                let active = Self.mix(0xBB743D, amber, 0.46 + 0.54 * fraction)
                color = focused ? Self.mix(active, 0xFFEDD0, 0.35) : active
            } else {
                let resting = support[name] ?? neutral
                color = focused ? Self.mix(resting, 0xCED9E4, 0.42) : resting
            }
            material.diffuse.contents = Studio.uiColor(color)
            for surface in surfaces[name] ?? [] {
                surface.isHidden = isolated && selection != nil && !focused
            }
        }
        frameInspection()
        setNeedsDisplay()
    }

    private func frameInspection() {
        let requested = isolated ? selection : nil
        guard !surfaces.isEmpty, requested != framedRegion else { return }
        framedRegion = requested
        floorNode.isHidden = requested != nil
        if let requested, let parts = surfaces[requested.rawValue] {
            var low = SIMD3<Float>(repeating: .infinity)
            var high = SIMD3<Float>(repeating: -.infinity)
            for part in parts {
                let box = part.boundingBox
                for x in [box.min.x, box.max.x] {
                    for y in [box.min.y, box.max.y] {
                        for z in [box.min.z, box.max.z] {
                            let point = part.simdConvertPosition(SIMD3(x, y, z), to: bodyNode)
                            low = simd_min(low, point)
                            high = simd_max(high, point)
                        }
                    }
                }
            }
            let center = (high + low) / 2
            inspectedSize = high - low
            bodyNode.pivot = SCNMatrix4MakeTranslation(center.x, center.y, center.z)
        } else {
            bodyNode.pivot = SCNMatrix4Identity
        }
        zoom = 1
        setPose()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != lastViewport else { return }
        lastViewport = bounds.size
        if framedRegion != nil { setPose() }
    }

    private static func mix(_ from: UInt32, _ to: UInt32, _ fraction: Double) -> UInt32 {
        func channel(_ shift: Int) -> UInt32 {
            let a = Double((from >> shift) & 255)
            let b = Double((to >> shift) & 255)
            return UInt32((a + (b - a) * fraction).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        var parent = superview
        while let ancestor = parent {
            if let scroll = ancestor as? UIScrollView {
                scroll.panGestureRecognizer.require(toFail: orbit)
                break
            }
            parent = ancestor.superview
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === orbit else { return true }
        let velocity = orbit.velocity(in: self)
        return abs(velocity.x) > abs(velocity.y)
    }

    @objc private func drag(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .changed:
            let d = gesture.translation(in: self)
            yaw += Float(d.x / max(bounds.width, 1)) * .pi * 1.8
            pitch = min(0.27, max(-0.27, pitch + Float(d.y) * 0.002))
            gesture.setTranslation(.zero, in: self)
            setPose()
        case .ended, .cancelled: didTurn?(cos(yaw) < 0)
        default: break
        }
    }

    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        if gesture.state == .changed {
            zoom = min(2, max(1, zoom * Float(gesture.scale)))
            gesture.scale = 1
            setPose()
        }
    }

    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        let hit = hitTest(gesture.location(in: self), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first
        var node = hit?.node
        while let surface = node {
            if let name = surface.name, let region = MuscleMapRegion(rawValue: name) {
                pick?(region)
                return
            }
            node = surface.parent
        }
        pick?(nil)
    }

    func apply(_ target: MuscleCameraTarget, animated: Bool) {
        guard target.revision != cameraRevision else { return }
        cameraRevision = target.revision
        snap(back: target.back, animated: animated)
    }

    private func snap(back: Bool, animated: Bool) {
        let angle: Float = (back ? .pi : 0) + 0.20
        let delta = atan2(sin(angle - yaw), cos(angle - yaw))
        yaw += delta
        pitch = 0
        zoom = 1
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.28 : 0
        setPose()
        SCNTransaction.commit()
    }

    private func setPose() {
        bodyNode.eulerAngles = SCNVector3(pitch, yaw, 0)
        var distance: Float = 4.65
        if framedRegion != nil {
            let aspect = Float(max(0.35, bounds.width / max(1, bounds.height)))
            let width = hypot(inspectedSize.x, inspectedSize.z)
            let height = max(inspectedSize.y, width / aspect)
            distance = max(0.45, height * 0.63 / tan(13 * Float.pi / 180) + width / 2)
        }
        cameraNode.position = SCNVector3(0, 0, distance / zoom)
        let angle = atan2(sin(yaw), cos(yaw))
        if abs(angle) < .pi / 4 { accessibilityValue = String(localized: "正面") }
        else if abs(angle) > .pi * 0.75 { accessibilityValue = String(localized: "背面") }
        else { accessibilityValue = String(localized: "侧面") }
        if zoom > 1.05, let side = accessibilityValue {
            accessibilityValue = side + " · " + Double(zoom).formatted(.number.precision(.fractionLength(1))) + "×"
        }
        setNeedsDisplay()
    }

    override func accessibilityIncrement() { rotateQuarter(1) }
    override func accessibilityDecrement() { rotateQuarter(-1) }

    private func rotateQuarter(_ sign: Float) {
        yaw += sign * .pi / 2
        setPose()
        didTurn?(cos(yaw) < 0)
    }
}
