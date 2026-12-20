// Build from the repository root on a Mac with Metal:
// xcrun swiftc -D GYMCOUNT_SYNC -parse-as-library "GymCount iOS/Features/FitnessCompanion"/{Core,Mesh,Animation}/*.swift "GymCount iOS/Features/FitnessCompanion"/Rendering/{CompanionRenderer,CompanionShaders,CompanionAngleShapes,CompanionPortraitMaterials,CompanionFeiyuMaterials,CompanionWatchFace}.swift scripts/render-companion-poster.swift -o /tmp/gymcount-poster
import Foundation
import ImageIO
import MetalKit

/// Render the first frame with the actual app materials. Used until the
/// real-time pipeline is ready and as a static fallback without Metal.
@main enum CompanionPoster {
    enum Failure: Error { case metal, export, arguments }

    static func main() throws {
        let catalog = URL(fileURLWithPath: "GymCount iOS/TrainingArtwork.xcassets")
        guard let device = MTLCreateSystemDefaultDevice() else { throw Failure.metal }
        let args = CommandLine.arguments
        if args.count == 3, args[1] == "--reactions" || args[1] == "--reaction-frames" {
            try renderReactions(device, to: URL(fileURLWithPath: args[2]), full: args[1] == "--reaction-frames")
            return
        }
        if args.count == 3, args[1] == "--rest" {
            try renderRest(device, to: URL(fileURLWithPath: args[2]))
            return
        }
        if args.count == 3, args[1] == "--speech" {
            try renderSpeech(device, to: URL(fileURLWithPath: args[2]))
            return
        }
        if args.count == 3, ["--social","--social-frames"].contains(args[1]) {
            try renderSocial(device, to: URL(fileURLWithPath: args[2]), full: args[1] == "--social-frames")
            return
        }
        if args.count == 3, args[1] == "--emotions" {
            try renderEmotions(device, to: URL(fileURLWithPath: args[2]))
            return
        }
        let selection: [CompanionCharacter]
        if args.count == 3, args[1] == "--character", let choice = CompanionCharacter(rawValue: args[2]) {
            selection = [choice]
        } else if args.count > 1 {
            let reference = args[1] == "--xinglan-reference"
            guard args.count == 3, reference || ["--xinglan-angles","--feiyu-angles"].contains(args[1]) else { throw Failure.arguments }
            try renderAngles(device, character: args[1] == "--feiyu-angles" ? .feiyu : .xinglan,
                             directory: URL(fileURLWithPath: args[2], isDirectory: true), reference: reference)
            return
        } else {
            selection = CompanionCharacter.allCases
        }
        for character in selection {
            let renderer = try CompanionRenderer(device: device, artwork: character.sourceArtwork(), character: character)
            var portrait = CompanionPose(.idle, character: character, progress: 0, time: 2.17, portrait: .goal)
            if character == .feiyu {
                // Keep the feather pin on her right. The goal view mirrors
                // the model to face the controls, but the card faces forward.
                portrait = CompanionPose(.idle, character: character, progress: 0, time: 1.72, rep: 0.29)
                portrait.view = CompanionPose.y(0.24) * CompanionPose.translation([0,-3,0])
                    * simd_inverse(portrait.joints[CompanionBone.head.rawValue])
                portrait.span = 71
            }
            let poses: [(String,CompanionPose)] = [
                ("portrait",portrait),
                ("idle",CompanionPose(.idle, character: character, progress: 0)),
                ("rest",CompanionPose(.rest, character: character, progress: 0)),
                ("goal",CompanionPose(.idle, character: character, progress: 0, portrait: .goal)),
                ("writing",CompanionPose(.idle, character: character, progress: 0, portrait: .writing))
            ]
            for (name,pose) in poses {
                let path = "\(character.assetPrefix)-\(name).imageset/sprite.png"
                try render(pose, with: renderer, to: catalog.appendingPathComponent(path))
            }
        }
    }

    // Freeze the same expression and secondary motion for every camera angle.
    // Include the views where the lip outline crosses the far cheek.
    static func renderAngles(_ device: MTLDevice, character: CompanionCharacter, directory: URL, reference: Bool) throws {
        let renderer = try CompanionRenderer(device: device, artwork: character.sourceArtwork(),
                                             character: character)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let expressions = [0: "idle", 35: "wink", 104: "smile"]
        var dynamics = CompanionDynamics()
        for i in 0...104 {
            let time = Float(i)/60
            var sample = CompanionPose(.idle, character: character, progress: 0, time: time,
                                       tap: i <= 35 ? time-0.18 : 12, rep: i > 35 ? time-1.4 : 12)
            dynamics.apply(to: &sample, at: Double(i)/60)
            guard let name = expressions[i] else { continue }
            let head = sample.joints[CompanionBone.head.rawValue]
            let pivot: SIMD3<Float> = character == .feiyu ? [0,-9.77,0] : [0,-9,-3]
            let zoom: Float = character == .feiyu ? 0.63 : 0.78
            let focus = CompanionPose.translation(pivot) * simd_float4x4(diagonal: [zoom,zoom,zoom,1])
            let angles = reference ? [0: [0, -90], 104: [26]][i] ?? [] : [-90,-78,-70,-62,-45,0,45,62,70,78,90]
            for angle in angles {
                var pose = sample
                var camera = CompanionPose.y(Float(angle) * .pi/180)
                if reference {
                    // Only frame, roll and zoom the camera to match each drawing's crop.
                    let grin = i == 104
                    let center = CompanionPose.translation(grin ? [-1.23,-0.13,0] : angle == 0 ? .zero : [-0.38,0.046,0])
                    let zoom: Float = grin ? 1.061 : angle == 0 ? 1 : 1.046
                    let scale = simd_float4x4(diagonal: [zoom,zoom,zoom,1])
                    camera = center * scale * CompanionPose.z(grin ? 0.128 : 0) * camera
                }
                pose.view = camera * focus * simd_inverse(head)
                pose.span = 25
                let url = directory.appendingPathComponent("\(name)_\(angle).png")
                try autoreleasepool { try render(pose, with: renderer, to: url, reference: reference) }
            }
        }
        guard !reference else { return }
        // Keep the actual wrist glance, including the downward gaze. A level
        // orbit around a frozen head misses the foreshortened lower lid.
        for side: Float in [-1, 1] {
            var motion = CompanionDynamics()
            for frame in 0...669 {
                let t = Float(frame)/60
                let u = max(0, min(1, (t-9.72)/2.2))
                let orbit = side * 1.59 * (1-u*u*(3-2*u))
                var pose = CompanionPose.Preview.closeup.sample(character: character, time: t, orbit: orbit)
                motion.apply(to: &pose, at: Double(frame)/60)
                if [648, 659, 669].contains(frame) {
                    let name = "glance_\(Int(side))_\(frame).png"
                    try autoreleasepool { try render(pose, with: renderer, to: directory.appendingPathComponent(name)) }
                }
            }
        }
    }

    // Hold camera, breathing and baseline blink at the same instant.
    static func renderEmotions(_ device: MTLDevice, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for ch in CompanionCharacter.allCases {
            let renderer = try CompanionRenderer(device: device, artwork: ch.sourceArtwork(), character: ch)
            for emotion in CompanionEmotion.allCases {
                let scene = CompanionScene(character: ch, bond: .close, feeling: .init(emotion: emotion))
                let sample = CompanionPose.Social(action: nil, age: 4, feeling: scene.feeling, time: 4)
                var pose = CompanionSocialClock.pose(scene, effect: sample, time: 4)
                pose.frameCloseup()
                var dynamics = CompanionDynamics()
                dynamics.apply(to: &pose, at: nil)
                let file = "\(ch.rawValue)-\(emotion).png"
                try autoreleasepool { try render(pose, with: renderer, to: directory.appendingPathComponent(file)) }
            }
        }
    }

    // 30 fps, with the recording starting on frame 18. Use the actual
    // resource keys and clock so the preview stays reproducible after edits.
    static func renderSpeech(_ device: MTLDevice, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let root = URL(fileURLWithPath: "GymCount iOS")
        let tracks = try JSONDecoder().decode([String: [String: Data]].self,
            from: Data(contentsOf: root.appendingPathComponent("CompanionSpeech.json")))
        let audio = try JSONDecoder().decode([String: Data].self,
            from: Data(contentsOf: root.appendingPathComponent("CompanionVoice-zh.json")))
        for ch in CompanionCharacter.allCases {
            let key = ch.rawValue + ".home.day"
            guard let clip = audio[key], let bytes = tracks["CompanionVoice-zh"]?[key],
                  let track = CompanionSpeech(bytes) else { throw Failure.export }
            try clip.write(to: directory.appendingPathComponent(ch.rawValue + ".m4a"))
            let scene = CompanionScene(character: ch, bond: .meeting, feeling: .init(emotion: .calm))
            let renderer = try CompanionRenderer(device: device, artwork: ch.sourceArtwork(), character: ch)
            var dynamics = CompanionDynamics()
            var clock = CompanionSocialClock()
            var performance = CompanionSpeech.Performance()
            clock.update(scene, playing: true)
            for i in 0..<120 {
                let time = Double(i) / 30
                let frame = track.frame(at: time - 0.6, duration: Double(bytes.count) / 150)
                var pose = clock.sample(at: time, speech: frame)
                pose.frameCloseup()
                performance.apply(frame, to: &pose, at: time)
                dynamics.apply(to: &pose, at: time)
                let file = ch.rawValue + String(format: "-%03d.png", i)
                try autoreleasepool { try render(pose, with: renderer, to: directory.appendingPathComponent(file)) }
            }
        }
    }

    static func renderRest(_ device: MTLDevice, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for ch in CompanionCharacter.allCases {
            let renderer = try CompanionRenderer(device: device, artwork: ch.sourceArtwork(), character: ch)
            let times: [Float] = [0,1.6,2.3,2.7,6.6,8.13,9,15.7,16.55,17.13,17.61,18.45,19.2,20.06,27.6,29.8]
            for group in 1...2 {
                for (i,t) in times.enumerated() {
                    let sample = CompanionRestMotion(time: t, character: ch, group: group, preparation: 30,
                                                     invites: group == 2, contact: group == 2 ? 8 : nil)
                    let pose = CompanionPose(.rest, character: ch, progress: 0, time: t, rest: sample)
                    let file = ch.rawValue + String(format: "-%d-%02d.png", group,i)
                    try autoreleasepool { try render(pose, with: renderer, to: directory.appendingPathComponent(file)) }
                }
            }
        }
    }

    // Deterministic side-by-side comparison in the native renderer.
    static func renderSocial(_ device: MTLDevice, to directory: URL, full: Bool) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for ch in CompanionCharacter.allCases {
            var scene = CompanionScene(character: ch, bond: .close, feeling: .init(emotion: .calm))
            let actions: [CompanionBehavior] = ch == .xinglan
                ? [.tilt,.hair,.sleeve,.watch,.gesture(.highFive),.notice,.gesture(.wave),.hair]
                : [.wink,.bounce,.sleeve,.watch,.gesture(.highFive),.hips,.shoulders,.gesture(.victory)]
            let touches: [CompanionTouch?] = [.head, nil, .outfit, .watch, .palm, nil, nil, .playful]
            let renderer = try CompanionRenderer(device: device, artwork: ch.sourceArtwork(), character: ch)
            var dynamics = CompanionDynamics()
            for (index, action) in actions.enumerated() {
                scene.touch = touches[index]
                for frame in 0..<90 {
                    let age = Float(frame)/30
                    let t = 4 + Float(index)*3 + age
                    let sample = CompanionPose.Social(action: action, age: age, feeling: scene.feeling, time: t,
                                                      response: scene.touch == nil ? nil : scene.response,
                                                      responseAge: age)
                    var pose = CompanionSocialClock.pose(scene, effect: sample, time: t)
                    dynamics.apply(to: &pose, at: Double(t))
                    guard full || [14,27,39,58].contains(frame) else { continue }
                    let file = ch.rawValue + String(format:"-%d-%02d.png",index,frame)
                    try autoreleasepool { try render(pose, with: renderer, to: directory.appendingPathComponent(file)) }
                }
            }
        }
    }

    static func renderReactions(_ device: MTLDevice, to directory: URL, full: Bool) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for character in CompanionCharacter.allCases {
            let renderer = try CompanionRenderer(device: device, artwork: character.sourceArtwork(), character: character)
            for gesture in CompanionGesture.allCases {
                var clock = CompanionGreetingClock()
                var motion = CompanionDynamics()
                let portrait = CompanionPose.Portrait.response(gesture)
                clock.update(playing: true, request: 0, portrait: portrait)
                for frame in 0...71 {
                    let t = Double(frame) / 30
                    var pose = clock.sample(character: character, resting: false, at: t, portrait: portrait)
                    motion.apply(to: &pose, at: t)
                    guard full || [14, 26, 38, 53].contains(frame) else { continue }
                    let file = "\(character.rawValue)-\(gesture.rawValue)-\(String(format: "%02d", frame)).png"
                    try autoreleasepool { try render(pose, with: renderer, to: directory.appendingPathComponent(file)) }
                }
            }
        }
    }

    static func render(_ pose: CompanionPose, with renderer: CompanionRenderer, to url: URL, reference: Bool = false) throws {
        let device = renderer.device
        let portrait = url.deletingLastPathComponent().lastPathComponent.hasSuffix("-portrait.imageset")
        let size = reference ? 896 : portrait ? 360 : 720
        func attachment(_ format: MTLPixelFormat, samples: Int, shared: Bool = false) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: size, height: size, mipmapped: false
            )
            desc.usage = .renderTarget
            desc.storageMode = shared ? .shared : .private
            desc.sampleCount = samples
            desc.textureType = samples > 1 ? .type2DMultisample : .type2D
            guard let texture = device.makeTexture(descriptor: desc) else { throw Failure.metal }
            return texture
        }
        let pass = MTLRenderPassDescriptor()
        let result = try attachment(CompanionRenderer.format, samples: 1, shared: true)
        let color = pass.colorAttachments[0]!
        color.loadAction = .clear
        color.clearColor = reference ? MTLClearColorMake(0.826, 0.843, 0.937, 1) : MTLClearColorMake(0, 0, 0, 0)
        if renderer.samples > 1 {
            color.texture = try attachment(CompanionRenderer.format, samples: renderer.samples)
            color.resolveTexture = result
            color.storeAction = .multisampleResolve
        } else {
            color.texture = result
            color.storeAction = .store
        }
        pass.depthAttachment.texture = try attachment(.depth32Float, samples: renderer.samples)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        guard let buffer = renderer.queue.makeCommandBuffer() else { throw Failure.metal }
        renderer.encode(pose, into: buffer, pass: pass)
        buffer.commit()
        buffer.waitUntilCompleted()
        if let error = buffer.error { throw error }

        let stride = 4 * size
        var pixels = Data(count: size * stride)
        pixels.withUnsafeMutableBytes { raw in
            result.getBytes(raw.baseAddress!, bytesPerRow: stride, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
        }
        let bitmap = CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
        guard let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap, provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        else { throw Failure.export }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.export }
    }
}
