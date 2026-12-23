import SwiftUI

// Reject vertical movement before recognition. The enclosing ScrollView must
// still be usable when a drag begins on the model, especially at large type.
struct CompanionRotation: UIViewRepresentable {
    @Binding var angle: Double
    var preview: ((Double?) -> Void)? = nil
    let tap: (CGPoint, CGSize) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(angle: $angle) }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.turn(_:)))
        pan.delegate = coordinator
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        let touch = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.touch(_:)))
        touch.require(toFail: pan)
        view.addGestureRecognizer(touch)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.angle = $angle
        context.coordinator.tap = tap
        context.coordinator.preview = preview
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.preview?(nil)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var angle: Binding<Double>
        var tap: ((CGPoint, CGSize) -> Void)?
        var preview: ((Double?) -> Void)? {
            willSet { if newValue == nil { preview?(nil) } }
        }

        @objc func touch(_ sender: UITapGestureRecognizer) {
            guard let view = sender.view else { return }
            tap?(sender.location(in: view), view.bounds.size)
        }

        init(angle: Binding<Double>) { self.angle = angle }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let movement = pan.velocity(in: pan.view)
            return abs(movement.x) > abs(movement.y)
        }

        @objc func turn(_ pan: UIPanGestureRecognizer) {
            let dx = pan.translation(in: pan.view).x
            let next = (angle.wrappedValue + Double(dx)/84).truncatingRemainder(dividingBy: 2 * .pi)
            // Continuous Metal playback samples the absolute drag directly.
            // Static views still need a binding update to request each redraw.
            if let preview {
                switch pan.state {
                case .began, .changed:
                    preview(next)
                    return
                case .ended:
                    preview(nil)
                default:
                    preview(nil)
                    return
                }
            }
            angle.wrappedValue = next
            pan.setTranslation(.zero, in: pan.view)
        }
    }
}

struct CompanionSky: View {
    let star: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height, unit = min(w,h)
            let center = CGPoint(x: w/2, y: h/2)
            let navy = Color(red: 0.076, green: 0.103, blue: 0.177)
            let light = star ? Color(red: 0.34, green: 0.91, blue: 1) : Color(red: 1, green: 0.77, blue: 0.44)
            let haze = star ? Color(red: 0.14, green: 0.33, blue: 0.55) : Color(red: 0.42, green: 0.29, blue: 0.34)
            let chart = Color(red: 1, green: 0.88, blue: 0.61)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [light.opacity(0.6),haze,navy]), center: center, startRadius: 0, endRadius: unit*0.58))
            func orbit(_ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
                CGPoint(x: center.x + radius*cos(angle), y: center.y + radius*sin(angle))
            }
            func sparkle(_ point: CGPoint, _ r: CGFloat, _ color: Color) {
                var path = Path()
                for i in 0..<8 {
                    let a = CGFloat(i) * .pi / 4
                    let d = i.isMultiple(of: 2) ? r : r*0.25
                    let p = CGPoint(x: point.x + d*cos(a), y: point.y + 1.36*d*sin(a))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            for i in 0..<86 {
                let x = CGFloat(i*131 % 97)/97, y = CGFloat((i*i*29+i*17) % 109)/109
                let p = CGPoint(x: x*w, y: y*h)
                if i % 11 == 0 { sparkle(p, 3, .white.opacity(0.8)) }
                else { context.fill(Path(ellipseIn: CGRect(origin: p, size: CGSize(width: 1.8, height: 1.8))),
                                    with: .color(.white.opacity(0.52))) }
            }
            for u in [0.334,0.35,0.406] {
                let r = unit*u
                let ring = Path(ellipseIn: CGRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r))
                context.stroke(ring, with: .color(chart.opacity(u == 0.35 ? 0.53 : 0.25)), lineWidth: 0.8)
            }
            for i in 0..<72 {
                let angle = CGFloat(i) * .pi / 36
                let major = i % 6 == 0
                var tick = Path()
                tick.move(to: orbit(unit*0.351,angle))
                tick.addLine(to: orbit(unit*(major ? 0.385 : 0.363),angle))
                context.stroke(tick, with: .color(chart.opacity(0.57)), lineWidth: 0.8)
                if major { sparkle(orbit(unit*0.406,angle),i % 18 == 0 ? 5 : 2.8, chart) }
            }
            let y = center.y+unit*0.431
            let floor = CGRect(x: center.x-0.325*unit, y: y-0.042*unit, width: 0.65*unit, height: 0.084*unit)
            context.fill(Path(ellipseIn: floor), with: .linearGradient(Gradient(colors: [light.opacity(0.35),navy]),
                                                                      startPoint: center, endPoint: CGPoint(x: w/2,y: h)))
            for inset in [0.0,0.045] {
                context.stroke(Path(ellipseIn: floor.insetBy(dx: unit*inset,dy: unit*inset*0.115)),
                               with: .color(light.opacity(0.62)), lineWidth: 0.9)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
