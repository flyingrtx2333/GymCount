import SwiftUI
import simd
@preconcurrency import SceneKit

final class MuscleSceneView: SCNView, UIGestureRecognizerDelegate {
    var pick: ((MuscleMapRegion?) -> Void)?
    var didTurn: ((MuscleCameraTarget) -> Void)?
    var onAnchorsChange: (([MuscleMapRegion: ProjectedMuscleAnchor]) -> Void)?

    private let bodyNode = SCNNode()
    private let sculptureNode = SCNNode()
    private let atlasNode = SCNNode()
    private let cameraNode = SCNNode()
    private lazy var floorNode = MuscleSceneLighting.footprint()
    private var framedRegion: MuscleMapRegion?
    private var inspectedSize = SIMD3<Float>.zero
    private var lastViewport = CGSize.zero
    private var sculptureMaterials: [String: SCNMaterial] = [:]
    private var atlasMaterials: [String: SCNMaterial] = [:]
    private var atlasSurfaces: [String: [SCNNode]] = [:]
    private var localAnchors: [MuscleMapRegion: (left: SIMD3<Float>, right: SIMD3<Float>)] = [:]
    private var sideAnchors: [MuscleMapRegion: (left: SIMD3<Float>, right: SIMD3<Float>)] = [:]
    private var lastProjectedAnchors: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]
    private var isolated = false
    private var contextVisible = false
    private var pinching = false
    private var displayedRegions: [MuscleMapRegion: Double] = [:]
    private var maximum: Double = 0
    private var selection: MuscleMapRegion?
    private var dark = false
    private var cameraRevision = 0
    private var yaw: Float = 0
    private var pitch: Float = 0
    private var zoom: Float = 1
    private var turning = false
    private var turnSequence = 0

    private lazy var orbit = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))

    func loadModel(inspector: Bool, onFailure: @escaping () -> Void) {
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
        cameraNode.camera?.screenSpaceAmbientOcclusionIntensity = 0.44
        cameraNode.camera?.screenSpaceAmbientOcclusionRadius = 0.042
        cameraNode.camera?.screenSpaceAmbientOcclusionBias = 0.0028
        cameraNode.camera?.screenSpaceAmbientOcclusionDepthThreshold = 0.055
        cameraNode.camera?.zNear = 0.1
        cameraNode.camera?.zFar = 15
        scene.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode
        setPose()

        MuscleSceneLighting.install(in: scene)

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
                let pose = MuscleCameraTarget(yaw: region.facesBack ? .pi : 0, revision: self.cameraRevision)
                self.snap(to: pose, animated: !UIAccessibility.isReduceMotionEnabled)
                self.didTurn?(pose)
                self.pick?(region)
                return true
            }
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sculpture = AnatomyAsset.sculpture
            let atlas = inspector || sculpture == nil ? AnatomyAsset.anatomy : nil
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let sculpture, let parts = self.attach(sculpture, to: self.sculptureNode) {
                    self.computeLocalAnchors(parts)
                }
                if let atlas, let parts = self.attach(atlas, to: self.atlasNode) {
                    self.atlasSurfaces = parts
                }
                guard !self.localAnchors.isEmpty || !self.atlasSurfaces.isEmpty else { onFailure(); return }
                self.recolor()
                self.isAccessibilityElement = true
                self.publishProjectedAnchors()
            }
        }
    }

    private func attach(_ source: SCNScene, to container: SCNNode) -> [String: [SCNNode]]? {
        guard let model = MuscleSceneModel(source, atlas: container === atlasNode) else { return nil }
        if container === sculptureNode { sculptureMaterials = model.materials }
        else { atlasMaterials = model.materials }
        container.addChildNode(model.root)
        bodyNode.addChildNode(container)
        return model.parts
    }

    private func computeLocalAnchors(_ surfaces: [String: [SCNNode]]) {
        // Each mesh origin is baked on a triangle of the muscle belly.
        // The dissection atlas and the outer cast have different surfaces.
        for region in MuscleMapRegion.allCases {
            guard let parts = surfaces[region.rawValue], parts.count == 2 else { continue }
            let points = parts.map { $0.simdConvertPosition(.zero, to: bodyNode) }
            guard let left = points.first(where: { $0.x < 0 }),
                  let right = points.first(where: { $0.x > 0 }) else { continue }
            localAnchors[region] = (left, right)
            let group = parts[0].parent
            if let a = group?.childNode(withName: "Side0", recursively: false),
               let b = group?.childNode(withName: "Side1", recursively: false) {
                let one = a.simdConvertPosition(.zero, to: bodyNode)
                let two = b.simdConvertPosition(.zero, to: bodyNode)
                sideAnchors[region] = one.x < two.x ? (one, two) : (two, one)
            }
        }
    }

    func update(regions: [MuscleMapRegion: Double], maximum: Double, selection: MuscleMapRegion?, isolated: Bool,
                contextVisible: Bool, dark: Bool) {
        guard displayedRegions != regions || self.selection != selection || self.maximum != maximum ||
                self.isolated != isolated || self.contextVisible != contextVisible || self.dark != dark else { return }
        displayedRegions = regions
        self.maximum = maximum
        self.selection = selection
        self.isolated = isolated
        self.contextVisible = contextVisible
        self.dark = dark
        recolor()
        publishProjectedAnchors()
    }

    private func recolor() {
        let inspecting = isolated && selection != nil && !atlasSurfaces.isEmpty
        sculptureNode.isHidden = inspecting
        atlasNode.isHidden = !inspecting && sculptureNode.parent != nil
        for (name, material) in sculptureMaterials {
            let region = MuscleMapRegion(rawValue: name)
            let focused = region != nil && region == selection
            let tint: UInt32
            let amount = region.flatMap { displayedRegions[$0] }
            if let amount {
                let heat = MuscleHeatPalette.color(for: amount, maximum: maximum)
                tint = MuscleHeatPalette.mix(heat, 0xFFF8EF, 0.15)
            } else {
                tint = 0xFFFFFF
            }
            material.setValue(Float(focused ? 1 : selection == nil ? 0 : -1), forKey: "focus")
            material.setValue(Float(amount == nil ? 0 : 1), forKey: "heat")
            material.diffuse.contents = Studio.uiColor(tint)
            material.setValue(Float(dark ? 0.93 : 0.53), forKey: "rimIntensity")
        }
        for (name, material) in atlasMaterials {
            let region = MuscleMapRegion(rawValue: name)
            let focused = region != nil && region == selection
            let color: UInt32 = focused ? 0xFFB226 : region.flatMap { displayedRegions[$0] }.map {
                MuscleHeatPalette.color(for: $0, maximum: maximum)
            } ?? 0xCBC9CB
            // Both the focus and the surrounding reference are from the
            // same atlas. Keep the cast out of this coordinate space.
            let reference = inspecting && contextVisible && !focused
            let locating = inspecting && contextVisible && focused
            material.lightingModel = reference ? .constant : .physicallyBased
            material.diffuse.contents = Studio.uiColor(reference ? (dark ? 0x606473 : 0xDADCE1) : color)
            material.shaderModifiers = reference ? [.fragment: MuscleSceneShaders.referenceShader] : nil
            material.emission.contents = focused ? Studio.uiColor(0x673400) : UIColor.black
            material.readsFromDepthBuffer = !locating
            material.writesToDepthBuffer = !locating
            for surface in atlasSurfaces[name] ?? [] {
                surface.isHidden = inspecting && !focused && (!contextVisible || name == "Fascia")
                surface.renderingOrder = reference ? 0 : 1
            }
        }
        frameInspection()
        setNeedsDisplay()
    }

    private func frameInspection() {
        let requested = isolated && !contextVisible ? selection : nil
        guard !atlasSurfaces.isEmpty, requested != framedRegion else { return }
        framedRegion = requested
        floorNode.isHidden = requested != nil
        if let requested, let parts = atlasSurfaces[requested.rawValue] {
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
        case .ended, .cancelled:
            didTurn?(currentPose)
            publishProjectedAnchors()
        default: break
        }
    }

    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        pinching = gesture.state == .began || gesture.state == .changed
        if gesture.state == .changed {
            zoom = min(2, max(1, zoom * Float(gesture.scale)))
            gesture.scale = 1
            setPose()
        } else {
            publishProjectedAnchors()
        }
    }

    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        guard !isolated || !contextVisible else { return }
        // A pin is a single target even on a shared triangle edge.
        let point = gesture.location(in: self)
        if let pin = lastProjectedAnchors.first(where: { $0.value.contains(point) }) {
            pick?(pin.key)
            return
        }
        let hit = hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first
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
        snap(to: target, animated: animated)
    }

    private func snap(to target: MuscleCameraTarget, animated: Bool) {
        let delta = atan2(sin(target.yaw - yaw), cos(target.yaw - yaw))
        yaw += delta
        pitch = target.pitch
        zoom = 1
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.28 : 0
        turnSequence += 1
        let sequence = turnSequence
        turning = animated
        SCNTransaction.completionBlock = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.turnSequence == sequence else { return }
                self.turning = false
                self.publishProjectedAnchors()
            }
        }
        setPose()
        SCNTransaction.commit()
    }

    private func setPose() {
        bodyNode.eulerAngles = SCNVector3(pitch, yaw, 0)
        cameraNode.camera?.fieldOfView = framedRegion == nil ? 12 : 25.5
        var distance: Float = 10.06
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

    private var currentPose: MuscleCameraTarget {
        MuscleCameraTarget(yaw: yaw, pitch: pitch, revision: cameraRevision)
    }

    private func publishProjectedAnchors() {
        guard bounds.width > 10, bounds.height > 10, !localAnchors.isEmpty, let onAnchorsChange else { return }
        let facingBack = currentPose.back
        let sideView = currentPose.side
        var projected: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]
        // Labels describe the full figure. Do not project across its hidden side
        // or reuse its anchor positions on the isolated anatomical mesh.
        if !isolated, !turning, !pinching, orbit.state != .changed,
           let camera = cameraNode.camera {
            // SCNView.projectPoint may still use the last rendered close-up while
            // restoring the figure. Project against the current vertical camera.
            let focalLength = bounds.height / (2 * tan(camera.fieldOfView * .pi / 360))
            // Query the immutable source even before SceneKit presents the
            // new frame. Each test ray passes through the actual screen point.
            guard let source = AnatomyAsset.sculpture?.rootNode else { return }
            let eye = cameraNode.simdConvertPosition(.zero, to: sculptureNode)
            let transform = sculptureNode.simdConvertTransform(matrix_identity_float4x4, to: cameraNode)
            let inverse = transform.inverse
            func project(_ local: SIMD3<Float>) -> CGPoint {
                let p = transform * SIMD4<Float>(local, 1)
                let scale = focalLength / CGFloat(-p.z)
                return CGPoint(x: bounds.midX + CGFloat(p.x) * scale, y: bounds.midY - CGFloat(p.y) * scale)
            }
            let options = [SCNHitTestOption.searchMode.rawValue: SCNHitTestSearchMode.closest.rawValue]
            let regions = zoom >= 1.18 ? [selection].compactMap { $0 }
                : MuscleMapRegion.callouts(back: facingBack, side: sideView, selection: selection, values: displayedRegions)
            for (index, region) in regions.enumerated() {
                func contains(_ sample: CGPoint) -> Bool {
                    guard bounds.contains(sample) else { return false }
                    let x = Float((sample.x - bounds.midX) / focalLength)
                    let y = Float((bounds.midY - sample.y) / focalLength)
                    let end = inverse * SIMD4<Float>(x * 12, y * 12, -12, 1)
                    let hit = source.hitTestWithSegment(from: SCNVector3(eye),
                                                        to: SCNVector3(end.x, end.y, end.z), options: options).first
                    return hit?.node.parent?.name == region.rawValue
                }
                // Try the outward-facing belly first at oblique angles.
                // Both candidates must pass the same full marker hit test.
                let pairs = sideView ? [sideAnchors[region], localAnchors[region]] : [localAnchors[region], sideAnchors[region]]
                for case let pair? in pairs {
                    let left = project(facingBack ? pair.right : pair.left)
                    let right = project(facingBack ? pair.left : pair.right)
                    if let pin = ProjectedMuscleAnchor.fit(
                        left: left, right: right, preferLeft: index != 1, width: bounds.width, contains: contains
                    ) {
                        projected[region] = pin
                        break
                    }
                }
            }
        }
        guard projected != lastProjectedAnchors else { return }
        lastProjectedAnchors = projected
        DispatchQueue.main.async { [weak self] in
            guard self?.lastProjectedAnchors == projected else { return }
            onAnchorsChange(projected)
        }
    }

    override func accessibilityIncrement() { rotateQuarter(1) }
    override func accessibilityDecrement() { rotateQuarter(-1) }

    private func rotateQuarter(_ sign: Float) {
        yaw += sign * .pi / 2
        setPose()
        didTurn?(currentPose)
    }
}
