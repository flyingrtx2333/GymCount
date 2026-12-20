import simd
import Foundation

// Xinglan • a coastal navigator. Hair, fasteners and fabric are solid geometry,
// so the silhouette and shadows follow the same pose as the training rig.
extension CompanionMeshBuilder {
    // Separate triangular faces keep the reflection sharp on a small cut stone.
    private mutating func seaGlass(_ center: V, _ size: V) {
        let ring = [V(0,1,0),V(-1,0,0),V(0,-1,0),V(1,0,0)]
        let colors = [0x67eaef,0x226eab,0x38bba8,0x344585]
        let crown = [0xb7f8fb,0x456bbb,0x90fff4,0x65d6e1]
        func facet(_ a: V, _ b: V, _ c: V, _ sign: Float, _ color: Int) {
            let normal = sign * simd_normalize(simd_cross(b-a,c-a))
            for point in [a,b,c] {
                indices.append(UInt32(vertices.count))
                vertices.append(Vertex(position: SIMD4(center+point,Float(joint.rawValue)),
                                       normal: SIMD4(normal,8), tint: SIMD4(rgb(color),1)))
            }
        }
        // A smaller second ring gives the bevel its own reflection in profile.
        for sign: Float in [-1,1] {
            for face in 0..<4 {
                let a = size*ring[face], b = size*ring[(face+1)%4]
                let step = size * V(0.06,0.03,0.58*sign)
                let u = a*0.64+step, v = b*0.64+step
                let peak = size * V(-0.18,0.11,sign)
                facet(a,b,v,sign,colors[face])
                facet(a,v,u,sign,crown[(face+3)%4])
                facet(u,v,peak,sign,crown[face])
            }
        }
    }

    private mutating func bezel(_ center: V, width: Float, height: Float, wire: Float) {
        surface(24,6,gold,4) { a,t in
            let b = t*2 * .pi
            return center + V((width+wire*cos(b))*sin(a),(height+wire*cos(b))*cos(a),wire*sin(b))
        }
    }

    mutating func navigatorAccessories() {
        // The shoulder ribbon uses the same moving clavicle as the brooch.
        joint = .jacket
        let first = vertices.count
        let path: [Ring] = [[-8.14,42.04,-1.72,1.13],[-8.3,43.04,1.65,1.45],
                            [-8.54,41.48,5.69,1.54],[-8.99,38.28,7.29,1.54],[-9.83,33.4,9.66,1.82],
                            [-10.71,29.64,10.5,1.83],[-12.6,24.68,7.1,0.04]]
        func ribbon(_ u: Float, _ t: Float) -> V {
            let r = Self.curve(path,t)
            return V(r.x+r.w*u,r.y+0.8*u*t,r.z+0.63*u+0.44*(1-u*u))
        }
        surface(17,30,indigo,7,open:true) { a,t in ribbon(1-a / .pi,t) }
        for i in first..<vertices.count {
            let row = Float((i-first)/17)/30, col = (i-first)%17
            let color = col < 6 ? rgb(0xd4cbd8) : rgb(0x505393)
            let fold = 0.68 + 0.23*pow(sin(6.8*row),2) + 0.09*cos(0.76*Float(col))
            vertices[i].tint = SIMD4(color*fold,1)
        }
        for sign: Float in [-1,1] {
            let rim = (0...20).map { i in Ring(ribbon(sign*0.92,Float(i)/20),0.105) }
            sweep(rim,gold,4,sides:6,steps:1)
        }
        let brooch = vertices.count
        bezel([-8.95,38.22,8.47],width:1.85,height:1.81,wire:0.18)
        compass([-8.95,38.22,8.54],2.04)
        seaGlass([-8.95,38.22,9.52],[0.6,0.78,0.4])
        for i in brooch..<vertices.count {
            let p = vertices[i].position
            vertices[i].position.z += 0.24*(p.x+8.95) - 0.45*(p.y-38.22)
        }
        for i in first..<vertices.count {
            vertices[i].bind(.leftClavicle,(vertices[i].position.y-29)/13)
        }
        // The same insignia is readable when the model turns its back.
        bezel([0,32.5,-7.76],width:2.68,height:2.68,wire:0.13)
        compass([0,32.5,-7.81],3.68,facing:-1)
        seaGlass([0,32.5,-9.26],[0.77,1.31,0.46])
    }

    mutating func compass(_ center: V, _ scale: Float, facing: Float = 1) {
        // Four long gold points around a raised, faceted sea-glass centre.
        let outline: [Float] = [1,0.36,0.57,0.36,1.27,0.36,0.57,0.36]
        for layer in 0...1 {
            let size: Float = layer == 0 ? scale : scale*0.53
            let level: Float = layer == 0 ? 0 : scale*0.24
            surface(16,3,layer == 0 ? gold : aqua,4) { a,t in
                let i = Int((a*8 / .pi).rounded())%8
                let r = size*outline[i]*(t < 0.1 || t > 0.9 ? 0.02 : 1)
                let depth = facing*(level+size*(t*0.53-0.13))
                return center + V(r*sin(a),r*cos(a),depth)
            }
        }
    }

    mutating func cyclingShorts(_ s: Float) {
        // Each cuff shares the thigh transform. Only the high waist blends
        // towards the pelvis so the leg cannot escape a raised hem.
        joint = s < 0 ? .leftThigh : .rightThigh
        let start = vertices.count
        let profile: [Ring] = [[-15.5,7.01,7.81,0],[-14.5,7.14,7.9,0],
                               [-11,7.39,8.15,0],[-7,7.82,8.78,-0.14],[-3,7.97,9.36,-0.36],
                               [1,7.51,9.21,-0.35],[4,6.6,8.4,-0.22],[7.5,5.78,7.59,0]]
        // Curve the hem up the outside of the quad. Trim follows the same
        // surface and skin weights, including when the thigh bends past 90°.
        func leg(_ a: Float, _ t: Float, offset: Float = 0) -> V {
            let r = Self.curve(profile,t)
            let side = s*sin(a)
            let rise = (1.1*side + 2.15*pow(max(0,side),3)) * (1-t)
            return V((r.y+offset)*sin(a),r.x+rise,(r.z+offset)*cos(a)+r.w)
        }
        if character == .feiyu {
            surface(48,28,0x38292b,23) { a,t in
                let point = leg(a,t)
                // Tuck the waist rings under the zipped hem on both sides.
                let tuck = min(1,max(0,(point.y-1)/6))
                return point * V(1-0.23*tuck,1-0.41*tuck,1-0.21*tuck)
            }
        } else {
            surface(48,28,indigo,7) { a,t in leg(a,t) }
            surface(11,14,0x38467d,7,open:true) { a,t in
                let flare = 0.87*(1-t)*(1-t)
                return leg(s*(1.571+flare*(a / .pi-1)),0.055+0.64*t,offset:0.054)
            }
            surface(48,3,0x464779,7) { a,t in leg(a,t*0.18,offset:0.062) }
            surface(48,2,gold,4) { a,t in leg(a,t*0.086,offset:0.14) }
            // Gold seams converge above the outer hem.
            for sign: Float in [-1,1] {
                let strip = (0...18).map { index -> Ring in
                    let f = Float(index)/18
                    let a = s*(1.571 - sign*0.86*(1-f)*(1-f))
                    return Ring(leg(a,0.055+0.64*f,offset:0.15),0.09+0.19*sin(.pi*f))
                }
                sweep(strip,gold,4,sides:6,steps:1)
            }
        }
        for i in start..<vertices.count {
            if character == .feiyu { vertices[i].tint.w = s }
            vertices[i].bind(s < 0 ? .leftWaist : .rightWaist,(vertices[i].position.y+6)/11)
        }
    }

    mutating func shortsYoke(_ color: Int) {
        joint = .hips
        // One continuous yoke rolls from the pelvis into the sash. Bending
        // at the waist must not expose a horizontal cut across the shorts.
        let yoke = vertices.count
        let seat: Ring = character == .feiyu ? [2,14.5,9.43,-0.18] : [2,14.5,9.25,0]
        loft([[-9.6,1,1.6,0],[-7.8,5.9,5.36,-0.22],[-5,10.87,7.77,0],
              [-1,14.02,9.04,0],seat,[6,13.85,8.95,0],
              [10,12.48,8.15,0],[14,10.94,7.14,0],[17,9.83,6.47,0]],color,7,sides:44,steps:3)
        for i in yoke..<vertices.count {
            if character == .feiyu {
                vertices[i].normal.w = 23
                vertices[i].tint.w = 0
                // Follow the jacket's hip-to-spine blend under the hem.
                // Keep the concealed waistband inside during a forward lean.
                let blend = (vertices[i].position.y-3)/7
                let tuck = 1-0.055*min(1,max(0,blend))
                vertices[i].position.x *= tuck
                vertices[i].position.z *= tuck
                vertices[i].bind(.lumbar,blend)
            } else {
                vertices[i].bind(.lumbar,(vertices[i].position.y+2)/9)
            }
        }
    }

    mutating func navigatorBelt() {
        shortsYoke(indigo)
        joint = .lumbar
        // Contour the sash to the waist. The front dips into the clasp.
        func sash(_ a: Float, _ t: Float) -> V {
            let dip = 1.49*pow(max(0,cos(a)),4)
            let y = 7.9 + 4.18*t - dip
            let width = 16.34 - 0.351*y
            let depth = 10.78 - 0.226*y
            return V(width*sin(a),y,depth*cos(a))
        }
        surface(48,5,0x38335f,7) { a,t in sash(a,t) }
        for seam: Float in [0,0.92] {
            surface(48,2,gold,4) { a,t in
                sash(a,seam+0.08*t) + V(0.09*sin(a),0,0.09*cos(a))
            }
        }
        bezel([0,8.49,9.36],width:2.64,height:2.15,wire:0.28)
        compass([0,8.49,9.48],3.07)
        seaGlass([0,8.49,10.76],[0.84,1.31,0.58])
        for side: Float in [-1,1] {
            for x: Float in [5.63,6.21] {
                let points = (0...6).map { i -> Ring in
                    let t = Float(i)/6
                    return Ring(sash((x+0.42*t)*side/14,t)+V(0.12*side,0,0.19),0.15)
                }
                sweep(points,gold,4,sides:6,steps:1)
            }
            let badge = V(side*9.87,9.41,6.76)
            bezel(badge,width:0.72,height:1,wire:0.17)
            seaGlass(badge,[0.54,0.9,0.53])
            // Store the slack per ring, with both ends tied to the sash.
            for offset: Float in [0,0.67] {
                let cord = (0...14).map { i -> Ring in
                    let t = Float(i)/14
                    let a = (0.14+0.66*t)*side
                    let y = (1.64+offset)*sin(.pi*t)
                    return Ring(sash(a,0.39)+V(0.4*side,-y,0.76+1.09*sin(.pi*t)),0.12)
                }
                let loop = vertices.count
                sweep(cord,gold,4,sides:6,steps:1)
                for i in loop..<vertices.count {
                    let t = Float((i-loop)/6)/Float(cord.count-1)
                    vertices[i].uv = [offset,max(0,sin(.pi*t))]
                }
            }
        }
        // The two cloth panels use the back of the turnaround. Each column
        // follows one seam from the belt to the asymmetric, gold-trimmed hem.
        for side: Float in [-1,1] {
            let start = vertices.count
            let hem: [Ring] = [[1,1250,508,30],[12,1277,523,33],[20,1304,540,37],
                               [27,1326,604,47],[31,1338,570,41],[29,1351,555,38],
                               [26,1339,524,33],[22,1327,484,25]]
            surface(36,28,ocean,7,open:true) { a,t in
                let u = a/(2 * .pi)
                let v = side < 0 ? t : 1-t
                let row = Self.curve(hem,u)
                let theta = 0.036+u*1.954
                // Ease out of the sash over the shorts. Below the hips the
                // fabric hangs in pleats instead of a widening cone.
                let length = v*row.w*1.07
                let curve = sin(min(1,length/8.5) * (.pi/2))
                let hip = curve + 0.22*sin(curve * .pi)
                let fold = (0.39*hip+1.26*v)*sin(17*u+1.1*v)
                let width = 13.48+4.1*hip+fold
                let depth = 8.78+3.1*hip+0.45*v+fold
                let flare = v*v*(row.x*0.72-17.58*sin(theta))
                return V(side*(sin(theta)*width+flare),8.5-length,-cos(theta)*depth-1.36*hip)
            }
            for i in start..<vertices.count {
                let row = (i-start)/36, col = (i-start)%36
                let v = Float(side < 0 ? row : 28-row)/28
                let u = Float(col)/35
                let bottom = Self.curve(hem,u)
                vertices[i].bind(.hips,v*2.4)
                vertices[i].normal.w = 19
                vertices[i].tint.y = u // transverse coordinate, independent of the printed artwork
                // An inside corner may swing across x = 0. Keep testing
                // against the original thigh even after the spring offset.
                vertices[i].tint.z = side
                vertices[i].tint.w = v
                let x = (1220+39*u)*(1-v)+bottom.y*v
                let y = 357+v*(bottom.z-357)
                vertices[i].uv = [x/1536,y/1024]
            }
        }
    }

    mutating func navigatorSleeve(_ s: Float) {
        // A gold cuff closes the puffed cap where it meets the upper arm.
        loft([[-13,4.12,4.61,0],[-12.6,4.33,4.7,0],[-10.8,4.54,4.96,0]],gold,4,sides:32)
        loft([[-12.61,4.39,4.77,0],[-11.46,4.51,4.91,0]],indigo,7,sides:32)
        guard s > 0 else { return } // opposite wrist carries the watch
        joint = .rightForearm
        loft([[-23.9,3.09,3.31,0],[-18,3.53,3.76,-0.15],[-12,4.06,4.28,-0.21],
              [-11,4.24,4.38,0]],indigo,7,sides:24)
        for y: Float in [-23.9,-12] {
            let r: Float = y < -20 ? 3.25 : 4.43
            loft([[y,r,r+0.24,0],[y+0.71,r+0.13,r+0.29,0]],gold,4,sides:24)
        }
        compass([0,-16,3.84],1.73)
        for side: Float in [-1,1] {
            sweep([[side*3.46,-11.74,2.71,0.11],[side*1.89,-14,3.65,0.21],
                   [0,-16.18,4.07,0.12],[side*2.86,-21.35,2.12,0.07]],gold,4,sides:6)
        }
        seaGlass([0,-16,4.53],[0.55,0.87,0.41])
    }

    mutating func navigatorBoot(_ s: Float) {
        joint = s < 0 ? .leftCalf : .rightCalf
        let ankle = -character.shinLength
        loft([[ankle+1,3.26,3.37,-0.2],[ankle+6,3.19,3.38,-0.45],[-32,3.57,3.8,-0.8],
              [-25,4.37,4.72,-1.08],[-18,5.08,5.36,-1],[-14,5.19,5.35,-0.79],
              [-8,4.94,5.16,-0.42],[-7,4.72,4.95,-0.39]],indigo,7,sides:32)
        loft([[-8.7,5.07,5.3,-0.5],[-7.9,5.08,5.31,-0.5]],gold,4,sides:32)
        for side: Float in [-1,1] {
            sweep([[side*4.75,-8.2,1.31,0.16],[side*3.36,-9.4,3.48,0.24],
                   [side*1.74,-12.6,4.33,0.19],[0,-17,4.44,0.08]],gold,4)
            sweep([[side*2.55,ankle+10,1.82,0.11],[side*1.33,ankle+8,2.68,0.22],
                   [0,ankle+5,3.06,0.12]],gold,4)
        }
        compass([0,-16.47,4.49],1.58)
        seaGlass([0,-16.47,5.16],[0.47,0.83,0.4])
    }
}
