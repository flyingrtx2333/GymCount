import SwiftUI
import simd
@preconcurrency import SceneKit

struct MuscleCameraTarget: Equatable {
    var yaw: Float = 0
    var pitch: Float = 0
    var revision = 0

    var back: Bool { cos(yaw) < 0 }
    var side: Bool { abs(cos(yaw)) < 0.7071 }
}

struct ProjectedMuscleAnchor: Equatable {
    let point: CGPoint
    let left: Bool
    let radius: CGFloat

    static let stroke: CGFloat = 0.8
    func contains(_ tap: CGPoint) -> Bool {
        hypot(tap.x - point.x, tap.y - point.y) <= radius + Self.stroke / 2
    }

    private static let directions: [CGPoint] = (0..<12).map { i in
        let angle = CGFloat(i) * .pi / 6
        return CGPoint(x: cos(angle), y: sin(angle))
    }

    // Prefer the original label side. Try its mirror before reducing the
    // marker on narrow muscle heads. An occluded pair gets no callout.
    static func fit(left: CGPoint, right: CGPoint, preferLeft: Bool, width: CGFloat,
                    contains: (CGPoint) -> Bool) -> Self? {
        for radius: CGFloat in [2.4, 1.6] {
            let extent = (radius + stroke / 2) / cos(.pi / 12) + 0.12
            for side in [preferLeft, !preferLeft] {
                let point = side ? left : right
                guard (side ? point.x : width - point.x) >= 73, contains(point) else { continue }
                if directions.allSatisfy({ unit in
                    contains(CGPoint(x: point.x + unit.x * extent, y: point.y + unit.y * extent))
                }) {
                    return Self(point: point, left: side, radius: radius)
                }
            }
        }
        return nil
    }
}

struct MuscleAnatomyView: UIViewRepresentable {
    let activity: RecordMuscleActivity
    let selected: MuscleMapRegion?
    let inspector: Bool
    let isolated: Bool
    let contextVisible: Bool
    let target: MuscleCameraTarget
    let reduceMotion: Bool
    let pick: (MuscleMapRegion?) -> Void
    let didTurn: (MuscleCameraTarget) -> Void
    let onAnchorsChange: ([MuscleMapRegion: ProjectedMuscleAnchor]) -> Void
    let unavailable: () -> Void
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> MuscleSceneView {
        let view = MuscleSceneView(frame: .zero, options: nil)
        view.loadModel(inspector: inspector, onFailure: unavailable)
        return view
    }

    func updateUIView(_ view: MuscleSceneView, context: Context) {
        view.pick = pick
        view.didTurn = didTurn
        view.onAnchorsChange = onAnchorsChange
        view.update(regions: activity.regions, maximum: activity.maximum, selection: selected, isolated: isolated,
                    contextVisible: contextVisible, dark: scheme == .dark)
        view.apply(target, animated: !reduceMotion)
    }
}

private enum AnatomyAsset {
    // Load and parse once, off the UI thread. Each view owns its materials and transforms.
    static let surface = UIImage(named: "MuscleSurface")
    static let sculpture = surface == nil ? nil : load("MuscleSculpture")
    static let anatomy = load("MuscleAnatomy")

    private static func load(_ name: String) -> SCNScene? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdc") else { return nil }
        return try? SCNScene(url: url, options: nil)
    }
}

final class MuscleSceneView: SCNView, UIGestureRecognizerDelegate {
    var pick: ((MuscleMapRegion?) -> Void)?
    var didTurn: ((MuscleCameraTarget) -> Void)?
    var onAnchorsChange: (([MuscleMapRegion: ProjectedMuscleAnchor]) -> Void)?

    private let bodyNode = SCNNode()
    private let sculptureNode = SCNNode()
    private let atlasNode = SCNNode()
    private let cameraNode = SCNNode()
    private lazy var floorNode = Self.footprint()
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

    private static func footprint() -> SCNNode {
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

    // A muted reference layer keeps the selected deep structure visible
    // without stacking transparent surfaces over the bones.
    private static let referenceShader = """
    #pragma opaque
    #pragma body
    float3 n = normalize(float3(_surface.normal));
    float front = saturate(dot(n, normalize(float3(_surface.view))));
    float key = saturate(dot(n, normalize(float3(-0.35, 0.76, 0.6))));
    float shade = 0.53 + 0.26 * front + 0.28 * key;
    _output.color = float4(float3(_surface.diffuse.rgb) * shade, 1);
    """

    // Mesh channels hold chart coverage, local occlusion and clearance
    // from the muscle border. They travel with the skin through a full orbit.
    private static let castGeometry = """
    #pragma varyings
    float3 sculpture;
    #pragma body
    out.sculpture = float3(_geometry.color.rgb);
    _geometry.color = float4(1);
    """

    private static let castShader = """
    #pragma arguments
    float cloth;
    float rimIntensity;
    float heat;
    float focus;
    #pragma opaque
    #pragma body
    float3 N = normalize(float3(_surface.normal));
    float3 V = normalize(float3(_surface.view));
    float3 tint = float3(_surface.diffuse.rgb);
    float3 atlas = float3(_surface.multiply.rgb);
    float3 eye = (scn_node.inverseModelViewTransform * float4(V, 0)).xyz;
    // Preserve fiber detail around the flanks. The sculpted face has zero chart weight.
    float turn = mix(0.30, 1.0, cloth) * smoothstep(0.50, 0.98, abs(eye.x));
    float weight = in.sculpture.x * (1.0 - turn);
    float occlusion = exp(-2.8 * in.sculpture.y);
    float3 L = normalize(float3(-0.49, 0.70, 0.55));
    float key = dot(N, L);
    float facing = saturate(dot(N, V));
    float bounce = saturate(dot(N, normalize(float3(0.77, 0.18, -0.42))));
    float spec = pow(saturate(dot(N, normalize(V + L))), 19.0);
    float diffuse = 0.053 + 0.51 * saturate(0.24 + 0.76 * key) + 0.115 * bounce + 0.112 * spec;
    float valley = 0.70 + 0.30 * smoothstep(0.0, 0.75, in.sculpture.z);
    float3 body = float3(0.99, 0.98, 1.0) * diffuse * occlusion * valley * mix(1.0, 0.135, cloth);
    float3 lit = tint * mix(body, atlas * (0.84 + 0.13 * key) + mix(0.065, 0.007, cloth), weight);
    lit *= 1.0 + heat * (0.60 + 2.1 * cloth);
    // Keep edge light out of occluded creases such as eyelids and nostrils.
    float rim = pow(1.0-facing,3.8) * (0.26 + 0.74 * smoothstep(-0.15, 0.9, N.y));
    lit += float3(0.75,0.69,0.64) * rim * rimIntensity * occlusion * occlusion * mix(1.0, 0.28, cloth);
    if (focus > 0.0) {
        // A warm, luminous inner stroke stays inside the selected triangles.
        float dist = in.sculpture.z;
        float feather = clamp(fwidth(dist), 0.014, 0.13);
        float border = 1.0 - smoothstep(0.14 - feather, 0.14 + feather, dist);
        float shade = mix(diffuse * occlusion, dot(atlas, float3(0.3,0.6,0.1)), weight * (1.0 - cloth));
        lit = float3(1.0, 0.43, 0.035) * (0.35 + 1.75 * shade) + 0.12 * spec;
        lit = mix(lit, float3(1.0, 0.87, 0.43), border);
    } else if (focus < 0.0) {
        lit = 0.72 * mix(lit, float3(dot(lit, float3(0.21,0.72,0.07))), 0.68);
    }
    _output.color = float4(lit, 1);
    """

    private func attach(_ source: SCNScene, to container: SCNNode) -> [String: [SCNNode]]? {
        let root = source.rootNode.clone()
        let regions = Set(MuscleMapRegion.allCases.filter {
            container === atlasNode || !MuscleMapRegion.atlasOnly.contains($0)
        }.map(\.rawValue))
        let names = regions.union(["Porcelain", "Shorts", "Bone", "Fascia", "Landmarks", "Neutral0", "Neutral1", "Neutral2"])
        var parts: [String: [SCNNode]] = [:]
        var materials: [String: SCNMaterial] = [:]
        let texture = container === sculptureNode ? AnatomyAsset.surface : nil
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
                    material.shaderModifiers = [.geometry: Self.castGeometry, .fragment: Self.castShader]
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
        if container === sculptureNode { sculptureMaterials = materials }
        else { atlasMaterials = materials }
        container.addChildNode(root)
        bodyNode.addChildNode(container)
        return parts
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
            material.shaderModifiers = reference ? [.fragment: Self.referenceShader] : nil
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
