import MetalKit
import simd

/// Geometry, textures and the pipeline are immutable and shared by the card and detail view.
final class CompanionRenderer: @unchecked Sendable {
    static let format = MTLPixelFormat.bgra8Unorm
    let device: MTLDevice
    let samples: Int
    let queue: MTLCommandQueue
    private let vertices, indices: MTLBuffer
    private let figureCount: Int
    private let depth: MTLDepthStencilState
    private let pipeline, caster: MTLRenderPipelineState
    private let contour, ground: MTLRenderPipelineState
    private let artwork: [MTLTexture]
    private let shadow: MTLTexture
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
            let options: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true]
            self.artwork = try mesh.textures.map { try loader.newTexture(data: $0, options: options) }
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
        figureCount = mesh.indices.count - CompanionMesh.floorIndices.count
    }

    func encode(_ pose: CompanionPose, into buffer: MTLCommandBuffer, pass: MTLRenderPassDescriptor,
                dial: MTLTexture? = nil) {
        let lightPass = MTLRenderPassDescriptor()
        lightPass.depthAttachment.texture = shadow
        lightPass.depthAttachment.loadAction = .clear
        lightPass.depthAttachment.clearDepth = 1
        lightPass.depthAttachment.storeAction = .store
        var view = pose.view
        var performance = pose.features
        var dynamics = pose.dynamics
        let facing = view * pose.joints[CompanionBone.head.rawValue]
        dynamics.orient(facing)
        var support = pose.clothSupport
        var parameters = SIMD4<Float>(pose.span, pose.blink.x, pose.blink.y, pose.smile)
        // Store the three affine rows. Both passes share the same skinning
        // calculation and the entire palette still fits inline in 4 KiB.
        let palette = pose.joints.map { transform in
            let rows = simd_transpose(transform)
            return simd_float3x4(rows.columns.0, rows.columns.1, rows.columns.2)
        }
        let floorCount = CompanionMesh.floorIndices.count
        let figureOffset = floorCount * MemoryLayout<UInt32>.stride
        for lighting in [true, false] {
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: lighting ? lightPass : pass) else { return }
            encoder.setDepthStencilState(depth)
            encoder.setVertexBuffer(vertices, offset: 0, index: 0)
            palette.withUnsafeBytes { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            }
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
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: figureCount, indexType: .uint32,
                                          indexBuffer: indices, indexBufferOffset: figureOffset)
            // A subpixel shell vanishes in small training cards. Keep those
            // on the original draw budget and use their material rim shading.
            if !lighting, let width = pass.colorAttachments[0].texture?.width, width >= 400 {
                var stroke = min(0.25,pose.span*(0.00095 + 0.52/Float(width)))
                encoder.setRenderPipelineState(contour)
                encoder.setVertexBytes(&stroke, length: MemoryLayout<Float>.stride, index: 6)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: figureCount, indexType: .uint32,
                                              indexBuffer: indices, indexBufferOffset: figureOffset)
            }
            encoder.endEncoding()
        }
    }
}
