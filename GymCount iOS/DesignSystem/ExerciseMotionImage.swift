import ImageIO
import SwiftUI
import UIKit

private final class ExerciseMotionFrames: @unchecked Sendable {
    let images: [CGImage]
    let times: [NSNumber]
    let duration: TimeInterval

    init?(source: CGImageSource, pixels: Int) {
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 1 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        var images: [CGImage] = [], starts: [TimeInterval] = []
        var elapsed: TimeInterval = 0
        for index in 0..<frameCount {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { return nil }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.08
            starts.append(elapsed)
            images.append(image)
            elapsed += max(0.02, delay)
        }
        self.images = images
        self.duration = elapsed
        self.times = starts.map { NSNumber(value: $0 / elapsed) }
    }
}

private actor ExerciseMotionCache {
    static let shared = ExerciseMotionCache()
    private let frames = NSCache<NSString, ExerciseMotionFrames>()

    init() { frames.totalCostLimit = 32 * 1024 * 1024 }

    func load(_ name: String, pixels: Int) -> ExerciseMotionFrames? {
        let key = "\(name)-\(pixels)" as NSString
        if let cached = frames.object(forKey: key) { return cached }
        guard !Task.isCancelled,
              let url = Bundle.main.url(forResource: "motion-" + name, withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let clip = ExerciseMotionFrames(source: source, pixels: pixels) else { return nil }
        let cost = clip.images.reduce(0) { $0 + $1.bytesPerRow * $1.height }
        frames.setObject(clip, forKey: key, cost: cost)
        return clip
    }
}

private struct ExerciseMotionLayer: UIViewRepresentable {
    let clip: ExerciseMotionFrames
    final class Surface: UIView {
        weak var showing: ExerciseMotionFrames?
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isUserInteractionEnabled = false
        view.layer.contentsGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        guard view.showing !== clip || view.layer.animation(forKey: "exercise") == nil else { return }
        view.showing = clip
        view.layer.contents = clip.images.first
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = clip.images
        animation.keyTimes = clip.times
        animation.duration = clip.duration
        animation.calculationMode = .discrete
        animation.repeatCount = .infinity
        view.layer.add(animation, forKey: "exercise")
    }

    static func dismantleUIView(_ view: Surface, coordinator: ()) {
        view.layer.removeAnimation(forKey: "exercise")
        view.layer.contents = nil
    }
}

struct ExerciseMotionImage: View {
    let exercise: ExerciseType
    let dimension: CGFloat
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clip: ExerciseMotionFrames?
    @State private var loaded: String?

    var body: some View {
        let pixels = [64, 128, 224, 320].first { CGFloat($0) >= dimension * displayScale } ?? 320
        let request = scenePhase == .active && !reduceMotion ? "\(exercise.rawValue)-\(pixels)" : nil
        Group {
            if let request, loaded == request, let clip {
                ExerciseMotionLayer(clip: clip)
            } else {
                Image(exercise.icon).renderingMode(.original).resizable().scaledToFit()
            }
        }
        .task(id: request) {
            guard let request else { loaded = nil; clip = nil; return }
            let next = await ExerciseMotionCache.shared.load(exercise.rawValue, pixels: pixels)
            guard !Task.isCancelled else { return }
            clip = next
            loaded = request
        }
    }
}
