#if GYMCOUNT_SYNC
import UIKit

/// A cue on the projected hand. Driven by the same frame as the skeleton,
/// without an additional timer, hit target, or SwiftUI updates.
@MainActor final class CompanionPalmLight {
    private let layer = CALayer()
    private let fade = CAGradientLayer()
    private let arc = CAShapeLayer()
    private let glints = CAShapeLayer()
    private let rays = CAShapeLayer()
    private var anchored = false

    init(on surface: CALayer, character: CompanionCharacter) {
        let tint = character == .xinglan
            ? UIColor(red: 0.25, green: 0.69, blue: 1, alpha: 1)
            : UIColor(red: 1, green: 0.46, blue: 0.15, alpha: 1)
        let light = character == .xinglan
            ? UIColor(red: 0.82, green: 0.98, blue: 1, alpha: 1)
            : UIColor(red: 1, green: 0.95, blue: 0.67, alpha: 1)
        surface.addSublayer(layer)
        // At portrait distance the legs extend past the square viewport.
        // Feather just the lower edge into the existing training room.
        fade.colors = [UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.locations = [0.87, 1]
        surface.mask = fade
        for shape in [arc, glints, rays] {
            shape.shadowOffset = .zero
            shape.shadowRadius = 3
            shape.shadowOpacity = 1
            shape.shadowColor = tint.cgColor
            shape.lineCap = .round
            shape.contentsScale = surface.contentsScale
            layer.addSublayer(shape)
        }
        // Leave the cuff and the palm clear.
        let halo = UIBezierPath()
        for (start, end): (CGFloat, CGFloat) in [(2.03, 3.72), (4.14, 5.38), (5.82, 7.25)] {
            halo.move(to: CGPoint(x: 48*cos(start), y: 48*sin(start)))
            halo.addArc(withCenter: .zero, radius: 48, startAngle: start, endAngle: end, clockwise: true)
        }
        arc.path = halo.cgPath
        arc.fillColor = nil
        arc.strokeColor = light.cgColor
        arc.lineWidth = 1.8
        let stars = UIBezierPath()
        for (x,y,r): (CGFloat, CGFloat, CGFloat) in [(-34,-34,6), (38,-30,8), (51,-18,3.6)] {
            stars.move(to: CGPoint(x: x, y: y-r*1.25))
            for p in [CGPoint(x: x+r, y: y), CGPoint(x: x, y: y+r*1.25),
                      CGPoint(x: x-r, y: y), CGPoint(x: x, y: y-r*1.25)] {
                stars.addQuadCurve(to: p, controlPoint: CGPoint(x: x, y: y))
            }
        }
        glints.path = stars.cgPath
        glints.fillColor = light.cgColor
        let burst = UIBezierPath()
        // Uneven little sprays on either side, clear of the wrist.
        for (a, r, length): (CGFloat, CGFloat, CGFloat) in [
            (-2.99, 39, 9), (-2.68, 41, 16), (-2.42, 43, 6), (-1.88, 44, 8),
            (-1.49, 46, 13), (-0.41, 44, 9), (0.13, 39, 18), (0.42, 40, 8), (0.96, 43, 6)
        ] {
            let x = r*cos(a), y = r*sin(a)
            burst.move(to: CGPoint(x: x-1.9*sin(a), y: y+1.9*cos(a)))
            burst.addLine(to: CGPoint(x: (r+length)*cos(a), y: (r+length)*sin(a)))
            burst.addLine(to: CGPoint(x: x+1.9*sin(a), y: y-1.9*cos(a)))
            burst.close()
        }
        rays.path = burst.cgPath
        rays.fillColor = light.cgColor
    }

    func remove() {
        layer.superlayer?.mask = nil
        layer.removeFromSuperlayer()
    }

    func update(_ pose: CompanionPose, bounds: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        fade.frame = bounds
        guard let cue = pose.palmCue else { layer.opacity = 0; return }
        let hand = CompanionTouchMap.raisedPalm(in: pose)
        let side = bounds.width
        let center = CGPoint(x: CGFloat(hand.x)*side, y: CGFloat(hand.y)*side)
        let radius = max(22, side*11.2/CGFloat(pose.span))
        let scale: CGFloat
        switch cue {
        case .offer(let age):
            anchored = true
            layer.position = center
            let pulse = 0.5 - 0.5*cos(4.4*age)
            scale = 1 + 0.075*CGFloat(pulse)
            layer.opacity = min(1, age/0.2)
            arc.opacity = 0.68 + 0.28*pulse
            rays.opacity = 0
        case .impact(let age):
            // Keep the flash at the contact point as the hand recoils.
            if !anchored { layer.position = center; anchored = true }
            let u = min(1, CGFloat(age)/0.52)
            scale = 0.68 + 0.82*(1-pow(1-u,3))
            layer.opacity = 1 - min(1,max(0,(age-0.13)/0.49))
            arc.opacity = max(0,1-age/0.09)
            rays.opacity = max(0,1-age/0.55)
        }
        let s = scale * radius/48
        layer.setAffineTransform(CGAffineTransform(scaleX: s, y: s))
    }
}
#endif
