#if GYMCOUNT_SYNC
import ImageIO
import SwiftUI
import UIKit

struct CompanionWorkoutPortrait: View {
    @ObservedObject var motion: PhoneLiveMotion
    let exercise: ExerciseType
    let animating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animating)) { timeline in
            let progress = animating ? motion.companionProgress(for: exercise, at: timeline.date) : 0
            CompanionAvatarFrame(clip: CompanionAvatarFrame.exerciseClip(exercise), progress: progress)
        }
    }
}

struct CompanionIdlePortrait: View {
    let resting: Bool
    let animating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animating)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            let progress = animating ? elapsed.truncatingRemainder(dividingBy: 4.8) / 4.8 : 0
            CompanionAvatarFrame(clip: resting ? "rest" : "idle", progress: progress)
        }
    }
}

struct CompanionAvatarFrame: View {
    let clip: String
    let progress: Double

    private static let atlases: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 15 * 1024 * 1024
        return cache
    }()

    static func exerciseClip(_ exercise: ExerciseType) -> String {
        let supported = exercise.preferredForNewWorkout
        return supported.hasCalibratedCounting ? supported.rawValue : "idle"
    }

    var body: some View {
        Group {
            if let art = frame {
                Image(decorative: art, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image("TrainingCompanion-idle")
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 120, height: 120)
        .accessibilityHidden(true)
    }

    // Each exercise atlas is a row-major 5×5 sheet baked from one articulated rig.
    // Index the pose by incoming training progress so a held rep stays held.
    private var frame: CGImage? {
        guard let atlas = Self.atlas(for: clip), atlas.width == atlas.height, atlas.width % 5 == 0 else { return nil }
        let lastFrame = clip == "rest" || clip == "idle" ? 16 : 24
        let index = Int((min(1, max(0, progress)) * Double(lastFrame)).rounded())
        let cell = atlas.width / 5
        return atlas.cropping(to: CGRect(x: index % 5 * cell, y: index / 5 * cell, width: cell, height: cell))
    }

    private static func atlas(for clip: String) -> CGImage? {
        let key = clip as NSString
        if let existing = atlases.object(forKey: key)?.cgImage { return existing }
        guard let data = NSDataAsset(name: "CompanionStudio-" + clip)?.data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        atlases.setObject(UIImage(cgImage: image), forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}
#endif
