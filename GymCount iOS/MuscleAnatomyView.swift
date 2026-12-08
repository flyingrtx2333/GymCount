import SwiftUI
import simd
@preconcurrency import SceneKit

struct MuscleCameraTarget: Equatable {
    var back = false
    var revision = 0
}

struct ProjectedMuscleAnchor: Equatable {
    let region: MuscleMapRegion
    let point: CGPoint
    let side: CGFloat // -1 for left side of viewport, +1 for right side
    let depth: Float
}

struct MuscleAnatomyView: UIViewRepresentable {
    let activity: RecordMuscleActivity
    let selected: MuscleMapRegion?
    let isolated: Bool
    let target: MuscleCameraTarget
    let reduceMotion: Bool
    let pick: (MuscleMapRegion?) -> Void
    let didTurn: (Bool) -> Void
    let onAnchorsChange: ([MuscleMapRegion: ProjectedMuscleAnchor]) -> Void
    let unavailable: () -> Void
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> MuscleSceneView {
        let view = MuscleSceneView(frame: .zero, options: nil)
        view.loadModel(onFailure: unavailable)
        return view
    }

    func updateUIView(_ view: MuscleSceneView, context: Context) {
        view.pick = pick
        view.didTurn = didTurn
        view.onAnchorsChange = onAnchorsChange
        view.update(regions: activity.regions, maximum: activity.maximum, selection: selected, isolated: isolated,
                    dark: scheme == .dark)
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
    var onAnchorsChange: (([MuscleMapRegion: ProjectedMuscleAnchor]) -> Void)?

    private let bodyNode = SCNNode()
    private let cameraNode = SCNNode()
    private lazy var floorNode = Self.footprint()
    private var framedRegion: MuscleMapRegion?
    private var inspectedSize = SIMD3<Float>.zero
    private var lastViewport = CGSize.zero
    private var materials: [String: SCNMaterial] = [:]
    private var surfaces: [String: [SCNNode]] = [:]
    private var localAnchors: [MuscleMapRegion: (left: SIMD3<Float>, right: SIMD3<Float>)] = [:]
    private var lastProjectedAnchors: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]
    private var isolated = false
    private var displayedRegions: [MuscleMapRegion: Double] = [:]
    private var maximum: Double = 0
    private var selection: MuscleMapRegion?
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
        cameraNode.camera?.fieldOfView = 25.5
        cameraNode.camera?.projectionDirection = .vertical
        // Sharper ambient occlusion accentuates muscle fiber separation and anatomical grooves.
        cameraNode.camera?.screenSpaceAmbientOcclusionIntensity = 0.88
        cameraNode.camera?.screenSpaceAmbientOcclusionRadius = 0.042
        cameraNode.camera?.screenSpaceAmbientOcclusionBias = 0.0028
        cameraNode.camera?.screenSpaceAmbientOcclusionDepthThreshold = 0.055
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
        // Studio 4-point medical illustration lighting: soft ambient, warm key, cool fill, crisp dual rim lights.
        light(.ambient, 230, 0xE6EEF8, at: SCNVector3Zero)
        light(.directional, 980, 0xFFF7EC, at: SCNVector3(-2.6, 3.8, 3.8))
        light(.directional, 260, 0xC2DDF4, at: SCNVector3(3.2, 0.9, 1.8))
        light(.directional, 560, 0xDDEEFF, at: SCNVector3(2.2, 1.9, -2.9))
        light(.directional, 360, 0xFFE8CC, at: SCNVector3(-2.4, 1.4, -2.6))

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
                self.publishProjectedAnchors()
            }
        }
    }

    // A refined contact shadow and architectural double-arc ring anchor the figure on stage.
    private static func footprint() -> SCNNode {
        let size = CGSize(width: 224, height: 224)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            let center = CGPoint(x: 112, y: 112)
            let ink = UIColor(white: 0, alpha: 0.28)
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                         colors: [ink.cgColor, ink.withAlphaComponent(0).cgColor] as CFArray,
                                         locations: [0, 1]) {
                ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 6,
                                       endCenter: center, endRadius: 96, options: [])
            }
            ctx.setStrokeColor(UIColor(white: 0.56, alpha: 0.42).cgColor)
            ctx.setLineWidth(1.1)
            for start in [0.12, Double.pi + 0.12] {
                ctx.addArc(center: center, radius: 102, startAngle: start, endAngle: start + 2.74, clockwise: false)
                ctx.strokePath()
            }
            ctx.setStrokeColor(UIColor(white: 0.56, alpha: 0.18).cgColor)
            ctx.setLineWidth(0.75)
            ctx.addArc(center: center, radius: 78, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
        }
        let plane = SCNPlane(width: 1.06, height: 0.78)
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
            let isMuscle = MuscleMapRegion(rawValue: name) != nil
            material.lightingModel = .physicallyBased
            material.metalness.contents = isMuscle ? 0.06 : 0.02
            material.roughness.contents = isMuscle ? 0.44 : (name == "Bone" ? 0.62 : 0.74)
            material.clearCoat.contents = isMuscle ? 0.16 : 0.0
            material.clearCoatRoughness.contents = 0.38
            self.materials[name] = material
            geometry.materials = [material]
            node.geometry = geometry
            self.surfaces[name, default: []].append(node)
        }
        guard Set(materials.keys) == names else { return false }
        bodyNode.addChildNode(root)
        computeLocalAnchors()
        return true
    }

    private func computeLocalAnchors() {
        var anchors: [MuscleMapRegion: (left: SIMD3<Float>, right: SIMD3<Float>)] = [:]
        for region in MuscleMapRegion.allCases {
            guard let parts = surfaces[region.rawValue], !parts.isEmpty else { continue }
            var leftSum = SIMD3<Float>.zero, leftCount: Float = 0
            var rightSum = SIMD3<Float>.zero, rightCount: Float = 0
            var allSum = SIMD3<Float>.zero, allCount: Float = 0
            for part in parts {
                let box = part.boundingBox
                let centerLocal = SIMD3<Float>(
                    (box.min.x + box.max.x) / 2,
                    (box.min.y + box.max.y) / 2,
                    (box.min.z + box.max.z) / 2
                )
                let point = part.simdConvertPosition(centerLocal, to: bodyNode)
                allSum += point
                allCount += 1
                if point.x < 0 {
                    leftSum += point
                    leftCount += 1
                } else {
                    rightSum += point
                    rightCount += 1
                }
            }
            let fallback = allCount > 0 ? allSum / allCount : .zero
            let left = leftCount > 0 ? leftSum / leftCount : fallback
            let right = rightCount > 0 ? rightSum / rightCount : fallback
            anchors[region] = (left, right)
        }
        localAnchors = anchors
    }

    func update(regions: [MuscleMapRegion: Double], maximum: Double, selection: MuscleMapRegion?, isolated: Bool,
                dark: Bool) {
        guard displayedRegions != regions || self.selection != selection || self.maximum != maximum ||
                self.isolated != isolated || self.dark != dark else { return }
        displayedRegions = regions
        self.maximum = maximum
        self.selection = selection
        self.isolated = isolated
        self.dark = dark
        recolor()
    }

    private func recolor() {
        let neutral: UInt32 = dark ? 0x627380 : 0x85939D
        let support: [String: UInt32] = [
            "Neutral0": neutral,
            "Neutral1": MuscleHeatPalette.mix(neutral, 0x263D4B, 0.14),
            "Neutral2": MuscleHeatPalette.mix(neutral, 0xBAC5CC, 0.12),
            "Landmarks": dark ? 0x5B6A76 : 0x8E99A1,
            "Fascia": dark ? 0x3D4B56 : 0x6D7B86,
            "Bone": dark ? 0x515E68 : 0xA8B0B5
        ]
        for (name, material) in materials {
            let region = MuscleMapRegion(rawValue: name)
            let focused = region != nil && region == selection
            let color: UInt32
            if let region, let amount = displayedRegions[region] {
                let active = MuscleHeatPalette.color(for: amount, maximum: maximum)
                color = focused ? MuscleHeatPalette.mix(active, 0xFFFFFF, 0.20) : active
                material.roughness.contents = focused ? 0.30 : 0.38
                material.emission.contents = Studio.uiColor(active).withAlphaComponent(focused ? 0.22 : 0.06)
            } else {
                let resting = support[name] ?? neutral
                color = focused ? MuscleHeatPalette.mix(resting, 0xDCE6F0, 0.45) : resting
                material.roughness.contents = region != nil ? (focused ? 0.38 : 0.52) : (name == "Bone" ? 0.62 : 0.74)
                material.emission.contents = focused ? Studio.uiColor(0xD5E2EE).withAlphaComponent(0.14) : UIColor.clear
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
        else { publishProjectedAnchors() }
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
        SCNTransaction.completionBlock = { [weak self] in
            DispatchQueue.main.async { self?.publishProjectedAnchors() }
        }
        setPose()
        SCNTransaction.commit()
    }

    private func setPose() {
        bodyNode.eulerAngles = SCNVector3(pitch, yaw, 0)
        var distance: Float = 4.55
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
        publishProjectedAnchors()
    }

    private func publishProjectedAnchors() {
        guard bounds.width > 10, bounds.height > 10, !localAnchors.isEmpty, let onAnchorsChange else { return }
        let facingBack = cos(yaw) < 0
        let midX = bounds.width / 2
        var projected: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]
        for (region, pair) in localAnchors {
            if isolated && selection != nil && selection != region { continue }
            if !isolated && region.facesBack != facingBack && selection != region { continue }

            let worldLeft = bodyNode.simdConvertPosition(pair.left, to: nil)
            let worldRight = bodyNode.simdConvertPosition(pair.right, to: nil)
            let pLeft = projectPoint(SCNVector3(worldLeft.x, worldLeft.y, worldLeft.z))
            let pRight = projectPoint(SCNVector3(worldRight.x, worldRight.y, worldRight.z))

            // Prefer the bilateral side closer to the camera, breaking ties by outward lateral reach.
            let useLeft: Bool
            if abs(pLeft.z - pRight.z) > 0.002 {
                useLeft = pLeft.z < pRight.z
            } else {
                useLeft = abs(CGFloat(pLeft.x) - midX) >= abs(CGFloat(pRight.x) - midX)
            }
            let chosen = useLeft ? pLeft : pRight
            let pt = CGPoint(x: CGFloat(chosen.x), y: CGFloat(chosen.y))
            guard pt.x.isFinite, pt.y.isFinite,
                  pt.x >= 0, pt.x <= bounds.width,
                  pt.y >= 0, pt.y <= bounds.height else { continue }
            let side: CGFloat = pt.x < midX ? -1 : 1
            projected[region] = ProjectedMuscleAnchor(region: region, point: pt, side: side, depth: chosen.z)
        }
        guard projected != lastProjectedAnchors else { return }
        lastProjectedAnchors = projected
        DispatchQueue.main.async {
            onAnchorsChange(projected)
        }
    }

    override func accessibilityIncrement() { rotateQuarter(1) }
    override func accessibilityDecrement() { rotateQuarter(-1) }

    private func rotateQuarter(_ sign: Float) {
        yaw += sign * .pi / 2
        setPose()
        didTurn?(cos(yaw) < 0)
    }
}
