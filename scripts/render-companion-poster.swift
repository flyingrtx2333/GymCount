// Build from the repository root on a Mac with Metal:
// xcrun swiftc -D GYMCOUNT_SYNC -parse-as-library "GymCount iOS/Features/FitnessCompanion"/{Core,Mesh,Animation}/*.swift "GymCount iOS/Features/FitnessCompanion"/Rendering/{CompanionRenderer,CompanionShaders}.swift scripts/render-companion-poster.swift -o /tmp/gymcount-poster
import Foundation
import ImageIO
import MetalKit

/// Render the first frame with the actual app materials. Used until the
/// real-time pipeline is ready and as a static fallback without Metal.
@main enum CompanionPoster {
    enum Failure: Error { case metal, export }

    static func main() throws {
        let catalog = URL(fileURLWithPath: "GymCount iOS/TrainingArtwork.xcassets")
        guard let device = MTLCreateSystemDefaultDevice() else { throw Failure.metal }
        for character in CompanionCharacter.allCases {
            let renderer = try CompanionRenderer(device: device, artwork: character.sourceArtwork(), character: character)
            let poses: [(String,CompanionPose)] = [
                ("portrait",CompanionPose(.idle, progress: 0, time: 2.17, portrait: .goal)),
                ("idle",CompanionPose(.idle, progress: 0)),
                ("rest",CompanionPose(.rest, progress: 0)),
                ("goal",CompanionPose(.idle, progress: 0, portrait: .goal)),
                ("writing",CompanionPose(.idle, progress: 0, portrait: .writing))
            ]
            for (name,pose) in poses {
                let path = "\(character.assetPrefix)-\(name).imageset/sprite.png"
                try render(pose, with: renderer, to: catalog.appendingPathComponent(path))
            }
        }
    }

    static func render(_ pose: CompanionPose, with renderer: CompanionRenderer, to url: URL) throws {
        let device = renderer.device
        let size = url.deletingLastPathComponent().lastPathComponent.hasSuffix("-portrait.imageset") ? 360 : 720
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
        color.clearColor = MTLClearColorMake(0, 0, 0, 0)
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
