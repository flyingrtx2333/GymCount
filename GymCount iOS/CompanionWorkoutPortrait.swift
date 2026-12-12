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

    @State private var art: RabbitArt?
    @State private var start = Date()
    @State private var tapped: (date: Date, request: Int)?
    @State private var counted: Date?

    private var clip: String {
        let current = exercise.preferredForNewWorkout
        if training && current.hasCalibratedCounting { return current.rawValue }
        return resting ? "rest" : "idle"
    }

    var body: some View {
        let clip = self.clip
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !animating)) { tick in
            let date = animating ? tick.date : start
            let tap = animating ? tapped.map { date.timeIntervalSince($0.date) } ?? 10 : 10
            let rep = animating ? counted.map { date.timeIntervalSince($0) } ?? 10 : 10
            let acting = RabbitActing(time: date.timeIntervalSince(start), tap: tap, rep: rep,
                                      training: training, resting: resting, request: tapped?.request ?? 0)
            let progress = training ? sensorProgress(at: date, rep: rep) : acting.gesture
            if let art {
                RabbitPortrait(art: art, progress: progress, acting: acting)
            } else {
                Image("TrainingCompanion-idle").resizable().scaledToFit()
            }
        }
        .frame(width: 120, height: 120)
        .accessibilityHidden(true)
        .task(id: clip) {
            // Keep the previous artwork visible while decoding the next pose.
            let prepared = await RabbitArt(clip: clip)
            guard !Task.isCancelled else { return }
            art = prepared
        }
        .onChange(of: request) {
            // A second tap still updates the reply. Finish the current wave
            // without snapping the raised paw down or swapping the winking eye.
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

    private func sensorProgress(at date: Date, rep: Double) -> Double {
        guard animating else { return 0 }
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

private struct RabbitActing {
    let training, resting: Bool
    let gaze, turn, breath, blink, wink, winkSide, interest: Double
    let nod, bounce, flick, earFollow, gesture, mouth: Double

    init(time: Double, tap: Double, rep: Double, training: Bool, resting: Bool, request: Int) {
        self.training = training
        self.resting = resting
        let cycle = time.truncatingRemainder(dividingBy: 9.6)
        let answer = pulse(tap, 0, 0.29, 1.27, 1.88)
        let beat = pulse(rep, 0, 0.18, 0.32, 0.79)
        interest = max(answer, beat)
        breath = (1 - cos(time * 1.92)) * 0.5
        blink = max(pulse(cycle, 1.62, 1.71, 1.74, 1.85),
                    pulse(cycle, 4.16, 4.24, 4.27, 4.39),
                    pulse(cycle, 4.48, 4.56, 4.58, 4.69),
                    pulse(cycle, 7.78, 7.87, 7.91, 8.05))
        winkSide = request.isMultiple(of: 2) ? 1 : -1
        wink = pulse(tap, 0.12, 0.25, 0.59, 0.78)
        // Eyes lead the neck. Look straight back at the user on contact.
        let look = pulse(cycle, 0.64, 0.88, 1.78, 2.19) - pulse(cycle, 3.41, 3.65, 4.7, 5.08)
        gaze = look * (1 - interest) - 0.54 * winkSide * pulse(tap, 0.06, 0.22, 0.55, 0.96)
        turn = (pulse(cycle, 0.78, 1.43, 1.83, 2.56) -
                pulse(cycle, 3.55, 4.22, 4.82, 5.49)) * (1 - interest)
            - 0.52 * winkSide * pulse(tap, 0.15, 0.56, 0.76, 1.35)
        nod = max(pulse(rep, 0.01, 0.16, 0.18, 0.42), pulse(tap, 0, 0.16, 0.18, 0.39))
        bounce = max(pulse(rep, 0.21, 0.43, 0.48, 0.81), pulse(tap, 0.18, 0.42, 0.46, 0.84))
        flick = pulse(cycle, 2.66, 2.79, 2.8, 3.18) - 0.35 * pulse(cycle, 2.89, 3.08, 3.12, 3.42)
        // The folded ear settles a few frames after the head.
        let reaction = min(tap, rep)
        earFollow = 0.26 * pulse(reaction, 0.07, 0.22, 0.25, 0.38)
            - 0.31 * pulse(reaction, 0.26, 0.49, 0.55, 0.79)
            + 0.09 * pulse(reaction, 0.63, 0.82, 0.84, 1.13)
        // Keep both hands on the weights in training. Outside a set the two
        // halves of this track raise the paw and then sweep it back and forth.
        let hello = pulse(cycle, 5.44, 6.16, 7.28, 8.04) * (resting ? 0.26 : 1)
        let wave = pulse(tap, 0.03, 0.56, 1.31, 1.89)
        let quiet = 0.09 * breath
        let ambient = quiet + hello * (0.84 + 0.16 * sin((cycle - 5.5) * 9.2) - quiet)
        let reply = 0.84 + 0.16 * sin(tap * (winkSide > 0 ? 8.4 : 9.7))
        gesture = ambient + wave * (reply - ambient)
        // A short, uneven silent cheer in response to the actual tap.
        mouth = max(0.65 * beat, pulse(tap, 0.04, 0.23, 0.3, 0.45),
                    0.57 * pulse(tap, 0.38, 0.52, 0.54, 0.69),
                    0.91 * pulse(tap, 0.61, 0.79, 0.88, 1.08),
                    0.53 * pulse(tap, 1, 1.16, 1.19, 1.41))
    }
}

private struct RabbitJoint: Decodable {
    let x, y, scale, roll, yaw: Double
    let frontX, frontY: Double
    static let tracks: [String: [Self]] = {
        guard let data = NSDataAsset(name: "CompanionStudio-rig")?.data else { return [:] }
        return (try? JSONDecoder().decode([String: [Self]].self, from: data)) ?? [:]
    }()
}

/// Each atlas is decoded once, then cropped into reusable views of its backing
/// image. A 36-view head and one two-layer workout fit in the cache together.
private actor RabbitAtlasCache {
    static let shared = RabbitAtlasCache()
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
        let columns = head ? 6 : 5
        let w = head ? 168 : 240
        let h = head ? 288 : 240
        guard atlas.width == columns * w,
              atlas.height == columns * h || (!head && atlas.height == 2 * columns * h),
              let sheet = rasterize(atlas) else { return nil }
        let regions = head ? [CGRect(x: 0, y: 0, width: 168, height: 160),
                              CGRect(x: 0, y: 160, width: 62, height: 128),
                              CGRect(x: 62, y: 160, width: 106, height: 128)]
                           : [CGRect(x: 0, y: 0, width: 240, height: 240)]
        var images: [Image] = []
        for row in 0..<(sheet.height / h) {
            for col in 0..<columns {
                for region in regions {
                    let box = region.offsetBy(dx: CGFloat(col * w), dy: CGFloat(row * h))
                    guard let piece = sheet.cropping(to: box) else { return nil }
                    images.append(Image(decorative: piece, scale: 2))
                }
            }
        }
        cache.setObject(Sheet(images), forKey: key, cost: sheet.bytesPerRow * sheet.height)
        return images
    }
}

private struct RabbitArt {
    let track: [RabbitJoint]
    let body, head: [Image]
    let range: Double

    @MainActor init?(clip: String) async {
        guard let track = RabbitJoint.tracks[clip], !track.isEmpty,
              let body = await RabbitAtlasCache.shared.load(clip),
              body.count == track.count || body.count == 2 * track.count,
              let head = await RabbitAtlasCache.shared.load("head") else { return nil }
        self.track = track
        self.body = body
        self.head = head
        range = clip == "bench_press" ? 0.36 : 1
    }
}

/// Keep the fractional part of both the measured pose and the head angle.
/// No interpolation across sensor packets or exercise changes happens here.
private struct RabbitSample {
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
              offset: Int = 0, stride: Int = 1, shift: CGSize = .zero) {
        let first = images[lower * stride + offset]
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
            layer.draw(images[upper * stride + offset],
                       in: rect.offsetBy(dx: x - shift.width, dy: y - shift.height))
        }
    }
}

private struct RabbitPortrait: View {
    let art: RabbitArt
    let progress: Double
    let acting: RabbitActing

    var body: some View {
        Canvas { context, size in
            let count = art.track.count
            let pose = RabbitSample(progress * Double(count - 1), count: count)
            let left = art.track[pose.lower]
            let right = art.track[pose.upper]
            let bounds = CGRect(origin: .zero, size: size)
            pose.draw(context, art.body, in: bounds)
            drawHead(context, x: pose.mix(left.x, right.x), y: pose.mix(left.y, right.y),
                     scale: pose.mix(left.scale, right.scale), roll: pose.mix(left.roll, right.roll),
                     yaw: pose.mix(left.yaw, right.yaw))
            if art.body.count > count {
                let shift = CGSize(width: right.frontX - left.frontX, height: right.frontY - left.frontY)
                pose.draw(context, art.body, in: bounds, offset: count, shift: shift)
            }
        }
    }

    private func drawHead(_ context: GraphicsContext, x: Double, y: Double, scale: Double,
                          roll: Double, yaw base: Double) {
        let a = acting
        let range = art.range
        let look = a.turn * (a.training ? 0.12 : 0.24)
        let baseYaw = min(0.34, max(-0.68, base))
        let angle = baseYaw * (1 - 0.32 * a.interest) + range * look
        let view = RabbitSample(angle / 0.04 + 21, count: art.head.count / 3)
        let yaw = (Double(view.lower - 21) + view.fraction) * 0.04
        let rise = range * (a.breath * 0.77 + a.bounce * 1.22 - 2.68 * a.nod)
        var head = context
        head.translateBy(x: x + 1.8 * a.turn * range, y: y - min(rise, y - 58 * scale))
        head.rotate(by: .radians(roll))
        head.scaleBy(x: scale, y: scale)
        let perk = 0.29 * a.flick + 0.21 * a.nod - 0.15 * a.bounce + 0.09 * a.breath
        var tall = head
        tall.translateBy(x: -7.53 * cos(yaw) - 3 * sin(yaw), y: -18.34)
        tall.rotate(by: .radians(-perk - 0.14 * a.wink))
        view.draw(tall, art.head, in: CGRect(x: -18, y: -43, width: 31, height: 64), offset: 1, stride: 3)
        var bent = head
        bent.translateBy(x: 15.195 * cos(yaw) - 3 * sin(yaw), y: -20.09)
        bent.rotate(by: .radians(0.12 * a.breath + a.earFollow - 0.13 * a.flick))
        view.draw(bent, art.head, in: CGRect(x: -11, y: -43, width: 53, height: 64), offset: 2, stride: 3)
        view.draw(head, art.head, in: CGRect(x: -42, y: -40, width: 84, height: 80), stride: 3)
        drawExpression(head, yaw: yaw)
    }

    // Project the LEDs onto the rotating glass. Every feature has its own
    // depth, so the far eye foreshortens and the smile stays on the visor.
    private func drawExpression(_ context: GraphicsContext, yaw: Double) {
        let a = acting
        let smile = a.training ? smooth(progress, 0.48, 0.92) : smooth(a.gesture, 0.18, 0.72)
        let joy = max(smile, a.interest)
        let sleep = a.resting ? 1 - max(a.interest, smooth(a.gesture, 0.09, 0.23)) : 0
        let down = a.training ? 1.7 * (1 - progress) : 0.7 * a.breath
        let cx = 3.13 * cos(yaw)
        let amber = Color(red: 1, green: 0.7, blue: 0.19)
        let warm = Color(red: 1, green: 0.94, blue: 0.62)

        for side in [-1.0, 1.0] {
            let happy = side == a.winkSide ? max(joy, a.wink) : joy * (1 - a.wink)
            let closure = max(sleep, happy, a.blink * (1 - a.wink))
            let width = 2.88 + 3.59 * closure
            let halfHeight = 5.23 - 4.25 * closure + 0.48 * happy
            let bend = (5.55 * happy - 3.27 * sleep) * (1 - 0.74 * a.blink)
            let dx = side * 12.45 + 2.85 * a.gaze + 0.72 * a.turn
            let y = 0.5 + down + 2.55 * happy - 1.31 * sleep - 1.6 * a.bounce
            var eye = context
            eye.translateBy(x: cx + dx * cos(yaw) + 28.9 * sin(yaw), y: y)
            eye.scaleBy(x: cos(yaw) - side * 0.23 * sin(yaw), y: 1)
            let top = -bend + 0.9 * happy
            let lid = 1.33 * halfHeight
            var shape = Path()
            shape.move(to: CGPoint(x: -width, y: 0))
            shape.addCurve(to: CGPoint(x: width, y: 0),
                           control1: CGPoint(x: -width, y: 1.33 * top - lid),
                           control2: CGPoint(x: width, y: 1.33 * top - lid))
            shape.addCurve(to: CGPoint(x: -width, y: 0),
                           control1: CGPoint(x: width, y: 1.33 * top + lid),
                           control2: CGPoint(x: -width, y: 1.33 * top + lid))
            shape.closeSubpath()
            let center = CGPoint(x: 0, y: top)
            eye.fill(Path(ellipseIn: CGRect(x: -12, y: top - 11, width: 24, height: 22)),
                     with: .radialGradient(Gradient(colors: [amber.opacity(0.52), .clear]),
                                           center: center, startRadius: 1, endRadius: 11))
            eye.fill(shape, with: .linearGradient(Gradient(colors: [warm, amber]),
                                                 startPoint: CGPoint(x: 0, y: top - halfHeight),
                                                 endPoint: CGPoint(x: 0, y: top + halfHeight + 1)))
            if closure < 0.65 {
                let glint = CGRect(x: -1.86, y: top - halfHeight * 0.69, width: 1.94, height: 2.5)
                eye.fill(Path(ellipseIn: glint), with: .color(.white.opacity(0.94 - closure)))
            }
            if joy > 0 {
                var blush = context
                blush.translateBy(x: cx + side * 16 * cos(yaw) + 27 * sin(yaw), y: 6.2)
                blush.scaleBy(x: cos(yaw) - side * 0.28 * sin(yaw), y: 1)
                let pink = Color(red: 1, green: 0.4, blue: 0.29)
                for x in [-1.6, 1.6] {
                    var mark = Path()
                    mark.move(to: CGPoint(x: x - 0.65, y: 1))
                    mark.addLine(to: CGPoint(x: x + 0.65, y: -1))
                    blush.stroke(mark, with: .color(pink.opacity(0.7 * joy)),
                                 style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
                }
            }
        }

        var lips = context
        lips.translateBy(x: cx + 29.05 * sin(yaw), y: 6.29 + 0.38 * down)
        lips.scaleBy(x: cos(yaw), y: 1)
        let open = a.mouth
        let width = 3.24 + 0.48 * joy + 0.86 * open
        var mouth = Path()
        mouth.move(to: CGPoint(x: -width, y: 0))
        let arc = 2.57 - 3.4 * open
        let lip = 4.11 + 3.25 * open
        mouth.addCurve(to: CGPoint(x: width, y: 0),
                       control1: CGPoint(x: -width * 0.54, y: arc),
                       control2: CGPoint(x: width * 0.54, y: arc))
        mouth.addCurve(to: CGPoint(x: -width, y: 0),
                       control1: CGPoint(x: width * 0.8, y: lip),
                       control2: CGPoint(x: -width * 0.8, y: lip))
        mouth.closeSubpath()
        lips.fill(mouth, with: .linearGradient(Gradient(colors: [warm, amber]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: 6)))
        lips.stroke(mouth, with: .color(warm), style: StrokeStyle(lineWidth: 0.91, lineJoin: .round))
    }
}
#endif
