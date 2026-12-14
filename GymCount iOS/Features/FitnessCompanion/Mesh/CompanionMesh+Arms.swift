import simd
import Foundation

extension CompanionMeshBuilder {
    mutating func arms(_ s: Float) {
        joint = s < 0 ? .leftArm : .rightArm
        limb([[-51,2.3,2.21,0],[-49,2.73,2.79,0],[-46,2.91,2.98,0],[-42,3.14,3.33,-0.14],[-38,3.68,3.85,-0.24],
              [-34,4.11,4.44,-0.18],[-31,4.21,4.43,-0.07],[-28,3.94,4.13,0],
              [-25,3.79,4.04,0],[-22,4.06,4.42,0.11],[-19,4.49,4.96,0.23],
              [-15,4.82,5.38,0.29],[-12,4.98,5.51,0.2],[-8,5.39,5.61,0.14],[-3,5.47,5.52,0],[1,4.7,4.9,0]],
             length: 25, hinge: s < 0 ? .leftElbowTop : .rightElbowTop)
        if star {
            navigatorSleeve(s)
        } else {
            // Overhanging rolled tee sleeves. The stripe continues over the shoulder.
            loft([[-15.62,5.58,6.15,0],[-15.76,7.08,7.36,0],[-14.61,8.02,8.19,0],[-12.94,7.71,8.07,0],
                  [-11.73,7.46,7.83,0],[-10.03,7.86,8.37,0],[-7.51,7.51,7.94,0],[-3.19,7.84,8.32,0],
                  [0.86,7.31,7.65,0],[3.96,5.62,6.14,0],[5.44,3.45,3.9,0],[5.89,0.11,0.1,0]],
                 mint,7,sides:28,steps:3)
            loft([[-15.6,6.79,7.1,0],[-15.13,7.86,8.16,0],[-14.03,8.1,8.34,0],
                  [-12.83,7.9,8.23,0],[-12.26,7.61,7.87,0]],0x8db6a0,7,sides:26)
            sweep([[-1.41*s,5.54,0,1.66],[1.5*s,5.99,0,1.74],[5.17*s,4.42,0,1.7],
                   [7.22*s,1.34,0,1.72],[7.77*s,-3.81,0,1.71],[7.54*s,-7.43,0,1.68],
                   [7.82*s,-10.1,0,1.68],[7.35*s,-12.67,0,1.58]],piping,7,axis:[0,1,0],flat:0.17)
        }
        joint = s < 0 ? .leftForearm : .rightForearm
        if s < 0 {
            loft([[-24.17,3.16,3.2,0],[-23.93,3.75,3.77,0],[-19.5,3.91,3.95,0],
                  [-19.18,3.28,3.47,0]],piping)
            // Rounded case and flat glass, centred on the touch plane.
            let dial = CompanionBone.dial
            let rim: [(Float, Float)] = [(0.85,2.38),(1,1.85),(1,0.62),(0.95,0.26),(0.9,0.19)]
            for glass in [false,true] {
                let profile = glass ? [(Float(0.92),Float(0.22)),(0.89,0.04),(0.84,0),(0.01,0)] : rim
                surface(40,profile.count-1,glass ? 0x22212b : 0xd6c4a4,4) { a,t in
                    let (size,depth) = profile[Int((t*Float(profile.count-1)).rounded())]
                    func edge(_ value: Float) -> Float { copysign(pow(abs(value),0.56),value) }
                    return dial + V(depth,3.25*size*edge(cos(a)),2.91*size*edge(sin(a)))
                }
            }
            let arc = (0...20).map { i -> Ring in
                let a = Float(i)*0.265
                return Ring(dial+V(-0.04,1.86*cos(a),1.86*sin(a)),0.16)
            }
            sweep(arc,lime,4,axis:[1,0,0],steps:1)
            rod(dial+V(-0.08,0,0),dial+V(-0.08,0.8,-0.73),0.13,piping)
            rod(dial+V(-0.08,0,0),dial+V(-0.08,0.58,0.94),0.13,piping)
        }
        oval([0,-24.85,0],[2.86,3.08,2.76],skin,6,sides:20)
        joint = s < 0 ? .leftHand : .rightHand
        oval([0,-1.25,0],[3.4,4.15,3.65],skin,6)
        oval([0,-3.05,0],[4.1,3.48,3.91],skin,6)
        for i: Float in [-1.5,-0.5,0.5,1.5] {
            oval([i*1.84,-4.12,2.61],[1.13,2.42-abs(i)*0.28,1.68],skin,6,sides:12)
        }
        oval([-s*3.2,-2.4,2.67],[1.85,2.76,1.95],skin,6)
        let palm: CompanionBone = s < 0 ? .leftPalm : .rightPalm
        joint = palm
        // Rounded metacarpals and a continuous heel, narrow at the wrist.
        loft([[-6.68,0.48,0.51,0],[-5.96,3.04,1.15,0],[-5.16,3.72,1.5,0.02],
              [-3.78,3.74,1.83,0.13],[-1.88,3.33,2.25,0.06],
              [0.1,2.78,2.46,0],[1.25,2.13,1.99,0],[1.74,0.2,0.3,0]],skin,6,sides:24)
        oval([s*1.74,-2.85,1.04],[1.94,2.48,1.14],skin,6,sides:16)
        for index in 0..<5 {
            let digit = CompanionDigit(s,index)
            let start = vertices.count
            let r = digit.radius, cap = digit.padRadius
            let shaft = digit.length - cap
            // Each ring has one weight along its centre line. The sides of a
            // bent joint must bend together, including the rounded fingertip.
            let rings = 20, sides = 12
            joint = digit.root
            surface(sides,rings,skin,6) { a,t in
                let row = t * Float(rings)
                let u = min(1,row/16)
                let theta = max(0,row-16) * 0.39
                let depth = -1.48 + (shaft+1.48)*u + cap*sin(theta)
                let width = r*(1.19-0.43*u)*cos(theta)
                return digit.along(depth) + V(sin(a)*width,0,-cos(a)*width)
            }
            for i in start..<vertices.count {
                let depth = digit.base.y - vertices[i].position.y
                if depth < 1.05 {
                    vertices[i].bind(palm, (1.05-depth)/2.5)
                } else if !digit.thumb && depth > digit.second-0.78 {
                    vertices[i].position.w = Float(digit.middle.rawValue)
                    vertices[i].bind(digit.end, (depth-digit.second+0.78)/1.56)
                } else {
                    vertices[i].bind(digit.middle, (depth-digit.first+0.82)/1.64)
                }
            }
        }
    }
}
