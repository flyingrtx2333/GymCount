import MetalKit
import simd

/// Geometry, textures and the pipeline are immutable and shared by the card and detail view.
final class CompanionRenderer: @unchecked Sendable {
    static let format = MTLPixelFormat.bgra8Unorm
    let device: MTLDevice
    let samples: Int
    let queue: MTLCommandQueue
    private let vertices, indices: MTLBuffer
    private let props: [(bone: CompanionBone, index: Int)]
    private let indexCount: Int
    private let depth: MTLDepthStencilState
    private let pipeline, caster: MTLRenderPipelineState
    private let contour, ground: MTLRenderPipelineState
    private let artwork: [MTLTexture]
    private let shadow: MTLTexture
    private let lightPass: MTLRenderPassDescriptor
    private let previewDial: MTLTexture

    enum Failure: Error { case allocation }

    let character: CompanionCharacter

    static func shaderMacros(_ character: CompanionCharacter) -> [String: NSNumber] {
        ["FEIYU": NSNumber(value: character == .feiyu ? 1 : 0)]
    }

    init(device: MTLDevice, artwork: Data, character: CompanionCharacter,
         sharingTexturesWith source: CompanionRenderer? = nil) throws {
        self.character = character
        self.device = device
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        self.samples = samples
        let mesh = try CompanionMesh(character: character, artwork: artwork)
        if let source, source.device === device, source.character.artworkName == character.artworkName {
            self.artwork = source.artwork
        } else {
            let loader = MTKTextureLoader(device: device)
            let options: [MTKTextureLoader.Option: Any] = [
                .SRGB: false, .generateMipmaps: true,
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)
            ]
            // Release each decoder's staging objects before loading the next atlas.
            self.artwork = try mesh.textures.map { data in
                try autoreleasepool { try loader.newTexture(data: data, options: options) }
            }
        }
        let options3D = MTLCompileOptions()
        options3D.preprocessorMacros = Self.shaderMacros(character)
        let lib = try device.makeLibrary(source: Self.shaders, options: options3D)
        let description = MTLRenderPipelineDescriptor()
        description.vertexFunction = lib.makeFunction(name: "poseVertex")
        description.fragmentFunction = lib.makeFunction(name: "shadeFloor")
        let output = description.colorAttachments[0]!
        output.pixelFormat = Self.format
        output.isBlendingEnabled = true
        output.sourceRGBBlendFactor = .sourceAlpha
        output.destinationRGBBlendFactor = .oneMinusSourceAlpha
        output.sourceAlphaBlendFactor = .one
        output.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        description.depthAttachmentPixelFormat = .depth32Float
        description.rasterSampleCount = samples
        ground = try device.makeRenderPipelineState(descriptor: description)
        // Only the contact shadow needs blending. Keep the figure opaque so
        // hidden fragments behind the hair and clothing can be rejected early.
        output.isBlendingEnabled = false
        description.fragmentFunction = lib.makeFunction(name: "shadeFigure")
        pipeline = try device.makeRenderPipelineState(descriptor: description)
        description.vertexFunction = lib.makeFunction(name: "contourVertex")
        description.fragmentFunction = lib.makeFunction(name: "contourFragment")
        contour = try device.makeRenderPipelineState(descriptor: description)
        // Only depth is needed for self-shadowing. Both views use the same
        // serial command queue, so the texture can be reused across frames.
        let light = MTLRenderPipelineDescriptor()
        light.depthAttachmentPixelFormat = .depth32Float
        light.vertexFunction = lib.makeFunction(name: "shadowVertex")
        caster = try device.makeRenderPipelineState(descriptor: light)
        let map = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: 640, height: 640, mipmapped: false
        )
        map.storageMode = .private
        map.usage = [.shaderRead, .renderTarget]
        guard let texture = device.makeTexture(descriptor: map) else { throw Failure.allocation }
        shadow = texture
        let lightPass = MTLRenderPassDescriptor()
        lightPass.depthAttachment.texture = texture
        lightPass.depthAttachment.loadAction = .clear
        lightPass.depthAttachment.clearDepth = 1
        lightPass.depthAttachment.storeAction = .store
        self.lightPass = lightPass
        let depthInfo = MTLDepthStencilDescriptor()
        depthInfo.depthCompareFunction = .less
        depthInfo.isDepthWriteEnabled = true
        precondition(CompanionBone.allCases.count * MemoryLayout<simd_float3x4>.stride < 4096)
        guard let queue = device.makeCommandQueue(), let depth = device.makeDepthStencilState(descriptor: depthInfo),
              let vb = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * MemoryLayout<CompanionMesh.Vertex>.stride),
              let ib = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * MemoryLayout<UInt32>.stride)
        else { throw Failure.allocation }
        guard let preview = CompanionWatchFace.preview.makeTexture(clock: "00:25", queue: queue) else {
            throw Failure.allocation
        }
        previewDial = preview
        self.queue = queue
        self.depth = depth
        vertices = vb
        indices = ib
        props = mesh.equipmentStarts
        indexCount = mesh.indices.count
    }

    func encode(_ pose: CompanionPose, into buffer: MTLCommandBuffer, pass: MTLRenderPassDescriptor,
                dial: MTLTexture? = nil) {
        // setVertexBytes copies the palette before returning. No heap array or
        // shared mutable scratch space is needed by concurrent viewports.
        withUnsafeTemporaryAllocation(of: simd_float3x4.self, capacity: pose.joints.count) { palette in
            for i in pose.joints.indices {
                let rows = simd_transpose(pose.joints[i])
                palette.initializeElement(at: i, to: simd_float3x4(rows.columns.0, rows.columns.1, rows.columns.2))
            }
            encode(pose, into: buffer, pass: pass, dial: dial, palette: UnsafeRawBufferPointer(palette))
        }
    }

    private func encode(_ pose: CompanionPose, into buffer: MTLCommandBuffer, pass: MTLRenderPassDescriptor,
                        dial: MTLTexture?, palette: UnsafeRawBufferPointer) {
        var view = pose.view
        var performance = pose.features
        var dynamics = pose.dynamics
        let facing = view * pose.joints[CompanionBone.head.rawValue]
        dynamics.orient(facing)
        var support = pose.clothSupport
        var parameters = SIMD4<Float>(pose.span, pose.blink.x, pose.blink.y, pose.smile)
        let floorCount = CompanionMesh.floorIndices.count
        // Inactive props have a zero linear transform. Skip their triangles
        // before skinning in all three passes, preserving the original order.
        func drawFigure(_ encoder: MTLRenderCommandEncoder) {
            var start = floorCount
            func draw(until end: Int) {
                guard end > start else { return }
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: end-start, indexType: .uint32,
                                              indexBuffer: indices, indexBufferOffset: start * MemoryLayout<UInt32>.stride)
            }
            for i in props.indices {
                let joint = pose.joints[props[i].bone.rawValue]
                if joint.columns.0 == .zero && joint.columns.1 == .zero && joint.columns.2 == .zero {
                    draw(until: props[i].index)
                    start = i+1 < props.count ? props[i+1].index : indexCount
                }
            }
            draw(until: indexCount)
        }
        for lighting in [true, false] {
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: lighting ? lightPass : pass) else { return }
            encoder.setDepthStencilState(depth)
            encoder.setVertexBuffer(vertices, offset: 0, index: 0)
            encoder.setVertexBytes(palette.baseAddress!, length: palette.count, index: 1)
            encoder.setVertexBytes(&view, length: MemoryLayout.size(ofValue: view), index: 2)
            encoder.setVertexBytes(&parameters, length: MemoryLayout.size(ofValue: parameters), index: 3)
            encoder.setVertexBytes(&performance, length: MemoryLayout.size(ofValue: performance), index: 4)
            encoder.setVertexBytes(&support, length: MemoryLayout.size(ofValue: support), index: 5)
            encoder.setVertexBytes(&dynamics, length: MemoryLayout.size(ofValue: dynamics), index: 7)
            if !lighting {
                if pose.joints[CompanionBone.floor.rawValue].columns.0.x != 0 {
                    encoder.setRenderPipelineState(ground)
                    pose.contacts.withUnsafeBytes { bytes in
                        encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 1)
                    }
                    encoder.drawIndexedPrimitives(type: .triangle, indexCount: floorCount, indexType: .uint32,
                                                  indexBuffer: indices, indexBufferOffset: 0)
                }
                encoder.setFragmentBytes(&performance, length: MemoryLayout.size(ofValue: performance), index: 2)
                encoder.setFragmentTexture(artwork[0], index: 0)
                encoder.setFragmentBytes(&dynamics.expression, length: MemoryLayout<SIMD4<Float>>.stride, index: 4)
                encoder.setFragmentTexture(artwork[1], index: 2)
                encoder.setFragmentTexture(artwork[2], index: 3)
                encoder.setFragmentTexture(dial ?? previewDial, index: 4)
                var sun = simd_transpose(facing) * SIMD4<Float>(-0.48,0.64,0.60,0)
                let scale = simd_length(facing.columns.0)
                sun /= scale
                // The fourth slot carries the view's lateral component in head space.
                sun.w = facing.columns.0.z / scale
                encoder.setFragmentBytes(&sun, length: MemoryLayout.size(ofValue: sun), index: 3)
                encoder.setFragmentTexture(shadow, index: 1)
                encoder.setFragmentBytes(&parameters, length: MemoryLayout.size(ofValue: parameters), index: 0)
            }
            encoder.setRenderPipelineState(lighting ? caster : pipeline)
            drawFigure(encoder)
            // A subpixel shell vanishes in small training cards. Keep those
            // on the original draw budget and use their material rim shading.
            if !lighting, let width = pass.colorAttachments[0].texture?.width, width >= 400 {
                var stroke = min(0.25,pose.span*(0.00095 + 0.52/Float(width)))
                encoder.setRenderPipelineState(contour)
                encoder.setVertexBytes(&stroke, length: MemoryLayout<Float>.stride, index: 6)
                drawFigure(encoder)
            }
            encoder.endEncoding()
        }
    }
}

// Only the resolved drawable survives this pass. Keep the 4x color samples
// and depth on the GPU tile, never the shadow map (sampled in a later pass).
struct CompanionRenderTargets {
    private var depth: MTLTexture?
    private var color: MTLTexture?

    mutating func pass(for output: MTLTexture, samples: Int) -> MTLRenderPassDescriptor? {
        if depth?.width != output.width || depth?.height != output.height ||
            depth?.sampleCount != samples || depth?.device !== output.device {
            self = Self()
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .depth32Float, width: output.width, height: output.height, mipmapped: false)
            descriptor.usage = .renderTarget
            descriptor.sampleCount = samples
            descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
            func texture(_ format: MTLPixelFormat) -> MTLTexture? {
                descriptor.pixelFormat = format
                #if !targetEnvironment(simulator)
                if output.device.supportsFamily(.apple1) {
                    descriptor.storageMode = .memoryless
                    if let texture = output.device.makeTexture(descriptor: descriptor) { return texture }
                }
                #endif
                descriptor.storageMode = .private
                return output.device.makeTexture(descriptor: descriptor)
            }
            if samples > 1 {
                guard let multisample = texture(output.pixelFormat) else { return nil }
                color = multisample
            }
            guard let attachment = texture(.depth32Float) else { return nil }
            depth = attachment
        }

        let pass = MTLRenderPassDescriptor()
        let target = pass.colorAttachments[0]!
        target.loadAction = .clear
        target.clearColor = MTLClearColorMake(0, 0, 0, 0)
        target.texture = color ?? output
        target.resolveTexture = color == nil ? nil : output
        target.storeAction = color == nil ? .store : .multisampleResolve
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        return pass
    }
}
