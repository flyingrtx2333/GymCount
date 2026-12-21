import simd
import Foundation

extension CompanionMeshBuilder {
    mutating func arms(_ s: Float) {
        joint = s < 0 ? .leftArm : .rightArm
        // Feiyu's short sleeve exposes the full taper from the upper arm
        // into the elbow. Keep the wrist socket and the hinge at -25 fixed.
        let elbow: [Ring] = character == .feiyu ? [
            [-34,4.02,4.29,-0.13],[-31,4.09,4.33,-0.04],[-28,3.85,4.08,-0.05],
            [-25,3.67,4.08,-0.18],[-22,3.94,4.36,0.06],[-19,4.41,4.93,0.29]
        ] : [
            [-34,4.11,4.44,-0.18],[-31,4.21,4.43,-0.07],[-28,3.94,4.13,0],
            [-25,3.79,4.04,0],[-22,4.06,4.42,0.11],[-19,4.49,4.96,0.23]
        ]
        let forearm: [Ring] = [[-51,2.3,2.21,0],[-49,2.73,2.79,0],[-46,2.91,2.98,0],
                               [-42,3.14,3.33,-0.14],[-38,3.68,3.85,-0.24]]
        let upper: [Ring] = [[-15,4.82,5.38,0.29],[-12,4.98,5.51,0.2],[-8,5.39,5.61,0.14],
                             [-3,5.47,5.52,0],[1,4.7,4.9,0]]
        limb(forearm + elbow + upper, length: 25, hinge: s < 0 ? .leftElbowTop : .rightElbowTop)
        if character == .feiyu {
            trackSleeve(s)
        } else {
            navigatorSleeve(s)
        }
        joint = s < 0 ? .leftForearm : .rightForearm
        if s < 0 {
            loft([[-24.17,3.16,3.2,0],[-23.93,3.75,3.77,0],[-19.5,3.91,3.95,0],
                  [-19.18,3.28,3.47,0]],character == .feiyu ? inset : piping)
            // The 41 mm screen runs across the forearm. The hand is
            // screen-right, the positive local Z axis is the top edge.
            let dial = CompanionBone.dial
            let rim: [(Float, Float)] = [(0.85,2.38),(1,1.85),(1,0.62),(0.95,0.26),(0.9,0.19)]
            for glass in [false,true] {
                let start = vertices.count
                let profile = glass ? [(Float(0.92),Float(0.22)),(0.89,0.04),(0.84,0),(0,0)] : rim
                surface(40,profile.count-1,glass ? 0 : 0xd6c4a4,glass ? 25 : 4) { a,t in
                    let (size,depth) = profile[Int((t*Float(profile.count-1)).rounded())]
                    func edge(_ value: Float) -> Float { copysign(pow(abs(value),0.56),value) }
                    return dial + V(depth,2.71*size*edge(cos(a)),3.31*size*edge(sin(a)))
                }
                if glass {
                    for i in start..<vertices.count {
                        let p = vertices[i].position
                        vertices[i].uv = [0.5-(p.y-dial.y)/5,0.5-(p.z-dial.z)/6.1]
                    }
                }
            }
        }
        oval([0,-24.85,0],[2.66,2.87,2.56],skin,6,sides:20)
        joint = s < 0 ? .leftHand : .rightHand
        closedGrip(s)
        let palm: CompanionBone = s < 0 ? .leftPalm : .rightPalm
        joint = palm
        // Shape the thumb mound and the arch of the knuckles in the palm
        // surface, so turning the wrist never exposes a separate pad seam.
        let profile: [Ring] = [
            [-6.78,0.54,0.58,0],[-6.19,3.08,1.12,0],[-5.13,3.66,1.44,0.02],
            [-3.8,3.74,1.72,0.06],[-2.52,3.52,1.97,0.04],[-1.24,3.02,2.14,0],
            [0.12,2.69,2.35,0],[1.25,2.13,1.99,0],[1.74,0.2,0.3,0]]
        surface(28,24,skin,6) { angle,t in
            let r = Self.curve(profile,t)
            let x = sin(angle), z = cos(angle)
            let pad = max(0,1-abs(r.x+3)/2.9)
            let arch = max(0,-r.x-4.4)
            let mound = pad*pad*(3-2*pad)*max(0,0.72*z+0.69*x*s)
            return V(x*r.y + s*0.33*mound,
                     r.x + arch*0.24*x*x,
                     z*r.z + r.w + 0.66*mound + arch*0.15*x*x)
        }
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
                // Narrow the shafts between the joints. Leave the pad and
                // the tip at their calibrated radius for watch contact.
                let jointDistance = min(abs(depth-digit.first),abs(depth-digit.second))
                let knuckle = max(0,1-jointDistance/1.12)
                let taper = 1.19 - 0.43*u - 0.08*sin(.pi*u)
                let width = r*(taper + 0.064*knuckle*knuckle)*cos(theta)
                let thickness = width*(1 - 0.09*sin(.pi*u))
                // Bury the first thumb ring inside the palm instead of
                // leaving a cut cylinder visible beside the wrist.
                let root = max(0,-depth/1.48)
                let inset: Float = digit.thumb ? 1.28*root*root : 0
                return digit.along(depth) + V(sin(a)*width - s*inset,0,-cos(a)*thickness)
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

    // Local X is the shaft, centred three centimetres below the wrist.
    // The heel of the palm sits behind it. Fingers close around the far
    // side with staggered tips, the thumb opposing the first two fingers.
    private mutating func closedGrip(_ s: Float) {
        loft([[-6.1,0.5,0.42,-1.62],[-5.46,3.26,1.12,-1.97],
              [-4.28,3.65,1.37,-2.43],[-3,3.49,1.26,-2.69],
              [-1.56,3.18,1.66,-2.05],[-0.4,2.81,2.19,-0.68],
              [0.92,2.32,1.95,-0.09],[1.6,0.6,0.7,0]],skin,6,sides:24)
        for i in 0..<4 {
            let x = (Float(i)-1.5)*1.76*s
            let r: Float = [0.91,0.95,0.89,0.77][i]
            let end: Float = [2.15,2.29,2.03,1.72][i]
            let y = -5.04 + 0.09*Float(i)
            sweep([[x*0.91,-4.14,-2.56,r*0.82],[x,y,-1.96,r*1.09],
                   [x,y-0.49,-0.36,r],[x,y-0.27,1.36,r*0.96],
                   [x,-4.1,2.29,r*0.89],[x*0.96,-3.17,2.4,r*0.83],
                   [x*0.93,-4.58+end,2.22,r*0.73],[x*0.92,-4.13+end,2.04,0.11]],
                  skin,6,axis:[1,0,0],sides:12,steps:3)
        }
        sweep([[-s*1.46,-0.49,-1,1.52],[-s*2.55,-0.69,0.23,1.37],
               [-s*3.1,-1.26,1.92,1.13],[-s*2.76,-2.22,3.27,1],
               [-s*1.55,-2.98,3.84,0.89],[-s*0.96,-3.23,3.81,0.14]],
              skin,6,axis:[0,1,0],sides:14,steps:3)
    }
}
