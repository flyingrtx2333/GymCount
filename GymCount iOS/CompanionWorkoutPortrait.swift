#if GYMCOUNT_SYNC
import ImageIO
import SwiftUI
import UIKit

/// Only the weight-bearing pose follows sensor time. Looking around, listening
/// and cheering have their own clock, even while the user holds a repetition.
struct CompanionPortrait: View {
    let exercise: ExerciseType
    let training: Bool
    let resting: Bool
    let motion: PhoneLiveMotion?
    let repetition: UUID?
    let request: Int
    let animating: Bool

    @State private var art: PartnerArt?
    @State private var start = Date()
    @State private var ponytail = PonytailMotion()
    @State private var tapped: (date: Date, request: Int)?
    @State private var counted: Date?

    private var clip: String {
        let current = exercise.preferredForNewWorkout
        if training && current.canStartWorkout { return current.rawValue }
        return resting ? "rest" : "idle"
    }

    var body: some View {
        let clip = self.clip
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !animating)) { tick in
            let date = animating ? tick.date : start
            let tap = animating ? tapped.map { date.timeIntervalSince($0.date) } ?? 10 : 10
            let rep = animating ? counted.map { date.timeIntervalSince($0) } ?? 10 : 10
            let acting = PartnerActing(time: date.timeIntervalSince(start), tap: tap, rep: rep,
                                      resting: resting, request: tapped?.request ?? 0)
            let progress = training ? exerciseProgress(at: date, rep: rep) : acting.gesture
            if let art {
                let sway = ponytail.sample(progress, clip: clip, at: date, enabled: animating)
                PartnerPortrait(art: art, progress: progress, acting: acting, sway: sway)
            } else {
                Image("TrainingCompanion-idle").resizable().scaledToFit()
            }
        }
        .frame(width: 120, height: 120)
        .accessibilityHidden(true)
        .task(id: clip) {
            // Keep the previous artwork visible while decoding the next pose.
            let prepared = await PartnerArt(clip: clip)
            guard !Task.isCancelled else { return }
            art = prepared
        }
        .onChange(of: request) {
            // A second tap still updates the reply. Finish the current wave
            // without snapping the raised hand down or swapping the winking eye.
            let now = Date.now
            guard animating, tapped.map({ now.timeIntervalSince($0.date) >= 1.9 }) ?? true else { return }
            tapped = (now, request)
        }
        .onChange(of: repetition) {
            counted = animating && training && repetition != nil ? .now : nil
        }
        .onChange(of: clip) {
            tapped = nil
            counted = nil
            start = .now
        }
    }

    private func exerciseProgress(at date: Date, rep: Double) -> Double {
        guard animating else { return 0 }
        // Manual exercises demonstrate the movement without synthesizing repetitions.
        if exercise.usesManualCounting {
            let period = exercise == .crunch ? 2.8 : 3.6
            return (1 - cos(date.timeIntervalSince(start) * 2 * .pi / period)) / 2
        }
        if let motion { return motion.companionProgress(for: exercise, at: date) }
        // Only the developer's "simulate one rep" preview has no sensor stream.
        return pulse(rep, 0, 0.8, 0.8, 1.75)
    }
}

private func smooth(_ value: Double, _ start: Double, _ end: Double) -> Double {
    let t = min(1, max(0, (value - start) / (end - start)))
    return t * t * (3 - 2 * t)
}

private func pulse(_ t: Double, _ start: Double, _ peak: Double, _ hold: Double, _ end: Double) -> Double {
    smooth(t, start, peak) * (1 - smooth(t, hold, end))
}

// Only the hair follows through. Never extrapolate the weights beyond the sensor sample.
private final class PonytailMotion {
    private var last: (clip: String, date: Date, position: Double)?
    private var angle = 0.0
    private var velocity = 0.0

    func sample(_ position: Double, clip: String, at date: Date, enabled: Bool) -> Double {
        defer { last = enabled ? (clip, date, position) : nil }
        guard enabled, let last, last.clip == clip, date.timeIntervalSince(last.date) < 0.12 else {
            angle = 0
            velocity = 0
            return 0
        }
        let interval = date.timeIntervalSince(last.date)
        guard interval > 0 else { return angle }
        let rate = min(1, max(-1, (position - last.position) / max(0.005, interval)))
        let drive = rate * (clip == "squat" || clip == "bulgarian_split_squat" ? 0.66 : 0.19)
        let step = interval / 5
        for _ in 0..<5 {
            velocity += ((drive - angle) * 140 - velocity * 14) * step
            angle += velocity * step
        }
        return angle
    }
}

private struct PartnerActing {
    let gesture, rise, hair, expression: Double

    init(time: Double, tap: Double, rep: Double, resting: Bool, request: Int) {
        let cycle = time.truncatingRemainder(dividingBy: 9.6)
        let breath = (1 - cos(time * 1.92)) / 2
        let nod = max(pulse(rep, 0, 0.16, 0.18, 0.42), pulse(tap, 0, 0.16, 0.18, 0.39))
        let bounce = max(pulse(rep, 0.21, 0.43, 0.48, 0.81), pulse(tap, 0.18, 0.42, 0.46, 0.84))
        rise = 0.42 * breath + 0.84 * bounce - 1.13 * nod
        hair = 0.11 * sin(time * 2.3) + 0.04 * sin(time * 3.2) + 0.29 * nod - 0.34 * bounce

        let hello = pulse(cycle, 5.44, 6.16, 7.28, 8.04) * (resting ? 0.24 : 1)
        let wave = pulse(tap, 0.03, 0.56, 1.31, 1.89)
        let quiet = 0.07 * breath
        let ambient = quiet + hello * (0.84 + 0.16 * sin((cycle - 5.5) * 9.2) - quiet)
        gesture = ambient + wave * (0.84 + 0.16 * sin(tap * 8.4) - ambient)

        let blink = max(pulse(cycle, 1.62, 1.71, 1.74, 1.85),
                        pulse(cycle, 4.16, 4.24, 4.27, 4.39),
                        pulse(cycle, 4.48, 4.56, 4.58, 4.69),
                        pulse(cycle, 7.78, 7.87, 7.91, 8.05))
        if (0.1..<0.67).contains(tap) {
            expression = request.isMultiple(of: 2) ? 2 : 3
        } else if (0.07..<0.47).contains(rep) || (0.67..<1.08).contains(tap) {
            expression = 4
        } else {
            expression = resting && gesture < 0.11 ? 1 : blink
        }
    }
}

private struct PartnerJoint: Decodable {
    let x, y, scale, roll, yaw: Double
    let frontX, frontY: Double
    static let tracks: [String: [Self]] = {
        guard let data = NSDataAsset(name: "CompanionStudio-rig")?.data else { return [:] }
        return (try? JSONDecoder().decode([String: [Self]].self, from: data)) ?? [:]
    }()
}

/// Each atlas is decoded once, then cropped into reusable views of its backing
/// image. The hair and face and one two-layer workout fit in the cache together.
private actor PartnerAtlasCache {
    static let shared = PartnerAtlasCache()
    private final class Sheet {
        let images: [Image]
        init(_ images: [Image]) { self.images = images }
    }

    private let cache: NSCache<NSString, Sheet> = {
        let cache = NSCache<NSString, Sheet>()
        cache.totalCostLimit = 21 * 1024 * 1024
        return cache
    }()

    // Cropping the ImageIO image directly retains its WebP provider. RenderBox
    // can then decode the whole atlas for each visible tile on every frame.
    private func rasterize(_ atlas: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let buffer = CGContext(data: nil, width: atlas.width, height: atlas.height,
                                     bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                     bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue |
                                         CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        buffer.setBlendMode(.copy)
        buffer.draw(atlas, in: CGRect(x: 0, y: 0, width: atlas.width, height: atlas.height))
        return buffer.makeImage()
    }

    func load(_ name: String) -> [Image]? {
        let key = name as NSString
        if let hit = cache.object(forKey: key) { return hit.images }
        guard let data = NSDataAsset(name: "CompanionStudio-" + name)?.data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }

        let head = name == "head"
        let tile = head ? 160 : 240
        let columns = atlas.width / tile
        guard columns > 0, atlas.width == columns * tile,
              atlas.height == atlas.width || (!head && atlas.height == 2 * atlas.width),
              let sheet = rasterize(atlas) else { return nil }
        var images: [Image] = []
        for row in 0..<(sheet.height / tile) {
            for col in 0..<columns {
                let box = CGRect(x: col * tile, y: row * tile, width: tile, height: tile)
                guard let piece = sheet.cropping(to: box) else { return nil }
                images.append(Image(decorative: piece, scale: 2))
            }
        }
        cache.setObject(Sheet(images), forKey: key, cost: sheet.bytesPerRow * sheet.height)
        return images
    }
}

private struct PartnerArt {
    let track: [PartnerJoint]
    let body, head: [Image]
    let range: Double

    @MainActor init?(clip: String) async {
        guard let track = PartnerJoint.tracks[clip], !track.isEmpty,
              let body = await PartnerAtlasCache.shared.load(clip),
              body.count == track.count || body.count == 2 * track.count,
              let head = await PartnerAtlasCache.shared.load("head"), head.count == 36 else { return nil }
        self.track = track
        self.body = body
        self.head = head
        range = (clip == "bench_press" || ExerciseType(rawValue: clip)?.usesManualCounting == true) ? 0.36 : 1
    }
}

/// Keep the fractional part of both the measured pose and the head angle.
/// No interpolation across sensor packets or exercise changes happens here.
private struct PartnerSample {
    let lower, upper: Int
    let fraction: Double

    init(_ position: Double, count: Int) {
        let position = min(Double(count - 1), max(0, position))
        lower = Int(position)
        upper = min(lower + 1, count - 1)
        fraction = position - Double(lower)
    }

    func mix(_ a: Double, _ b: Double) -> Double { a + fraction * (b - a) }

    func draw(_ context: GraphicsContext, _ images: [Image], in rect: CGRect,
              offset: Int = 0, shift: CGSize = .zero) {
        let first = images[lower + offset]
        guard fraction > 0 else {
            context.draw(first, in: rect)
            return
        }
        // Align the moving hands before blending. Add the two premultiplied
        // samples in isolation so the backdrop never bleeds through the pose.
        let x = shift.width * fraction
        let y = shift.height * fraction
        context.drawLayer { layer in
            layer.opacity = 1 - fraction
            layer.draw(first, in: rect.offsetBy(dx: x, dy: y))
            layer.blendMode = .plusLighter
            layer.opacity = fraction
            layer.draw(images[upper + offset],
                       in: rect.offsetBy(dx: x - shift.width, dy: y - shift.height))
        }
    }
}

private struct PartnerPortrait: View {
    let art: PartnerArt
    let progress: Double
    let acting: PartnerActing
    let sway: Double

    var body: some View {
        Canvas { context, size in
            let count = art.track.count
            let pose = PartnerSample(progress * Double(count - 1), count: count)
            let left = art.track[pose.lower]
            let right = art.track[pose.upper]
            let bounds = CGRect(origin: .zero, size: size)
            // The bake uses a shared 160 px cell and the same neck pivot for the hair
            // and face. The ponytail stays behind both arms even in a shoulder press.
            var head = context
            head.translateBy(x: pose.mix(left.x, right.x),
                             y: pose.mix(left.y, right.y) - art.range * acting.rise)
            head.rotate(by: .radians(pose.mix(left.roll, right.roll)))
            let scale = pose.mix(left.scale, right.scale) / 0.255
            head.scaleBy(x: scale, y: scale)
            let rect = CGRect(x: -115, y: -62, width: 160, height: 160)
            let front = left.yaw == 0
            let hair = PartnerSample(6 + 8 * art.range * (sway + acting.hair), count: 13)
            hair.draw(head, art.head, in: rect, offset: front ? 13 : 0)
            pose.draw(context, art.body, in: bounds)
            let face = PartnerSample(acting.expression, count: 5)
            face.draw(head, art.head, in: rect, offset: front ? 31 : 26)
            if art.body.count > count {
                let shift = CGSize(width: right.frontX - left.frontX, height: right.frontY - left.frontY)
                pose.draw(context, art.body, in: bounds, offset: count, shift: shift)
            }
        }
    }
}
#endif
