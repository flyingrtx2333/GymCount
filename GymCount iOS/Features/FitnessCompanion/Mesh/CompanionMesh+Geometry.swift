import simd
import Foundation

extension CompanionMeshBuilder {
    func rgb(_ c: Int) -> V {
        V(Float(c >> 16), Float((c >> 8) & 255), Float(c & 255)) / 255
    }

    // Weld normals across each seam. Rings can be elliptical, bent or offset.
    mutating func surface(_ columns: Int, _ rows: Int, _ color: Int, _ material: Float = 0, open: Bool = false,
                                  _ point: (Float, Float) -> V) {
        let base = vertices.count
        let tint = rgb(color)
        let segments = open ? columns-1 : columns
        for j in 0...rows {
            for i in 0..<columns {
                let a = Float(i) * (2 * .pi / Float(segments))
                let p = point(a, Float(j) / Float(rows))
                vertices.append(Vertex(position: SIMD4(p, Float(joint.rawValue)),
                                       normal: SIMD4(0, 0, 0, material),
                                       tint: SIMD4(tint,sin(a))))
            }
        }
        for j in 0...rows {
            for i in 0..<columns {
                let ix = base + j * columns + i
                let next = open ? ix + (i == segments ? 0 : 1) : base + j*columns + (i+1)%columns
                let prev = open ? ix - (i == 0 ? 0 : 1) : base + j*columns + (i+columns-1)%columns
                let u = vertices[next].position - vertices[prev].position
                let v = vertices[j < rows ? ix + columns : ix].position - vertices[j > 0 ? ix - columns : ix].position
                let n = simd_cross(V(u.x,u.y,u.z), V(v.x,v.y,v.z))
                vertices[ix].normal = SIMD4(n / max(0.000001, simd_length(n)), material)
                if j < rows && i < segments {
                    let a = UInt32(ix), b = UInt32(next), step = UInt32(columns)
                    indices.append(contentsOf: [a,b,a+step, b,b+step,a+step])
                }
            }
        }
    }

    static func curve(_ keys: [Ring], _ t: Float) -> Ring {
        let q = t * Float(keys.count - 1)
        let i = min(Int(q), keys.count - 2)
        let a = keys[max(i - 1, 0)], b = keys[i], c = keys[i + 1], d = keys[min(i + 2, keys.count - 1)]
        let f = q - Float(i), k = 1 - f
        let middle = b * (k*k*(1+2*f)) + c * (f*f*(1+2*k))
        return middle + ((c-a)*k - (d-b)*f) * (0.5*f*k)
    }

    // Each key is (height, half width, half depth, forward shift).
    mutating func loft(_ keys: [Ring], _ color: Int, _ finish: Float = 0,
                               at origin: V = .zero, sides: Int = 16, steps: Int = 2) {
        surface(sides, (keys.count-1)*steps, color, finish) { a, t in
            let r = Self.curve(keys,t)
            return origin + V(sin(a)*max(0.04,r.y), r.x, cos(a)*max(0.04,r.z)+r.w)
        }
    }

    mutating func oval(_ p: V, _ size: V, _ color: Int, _ finish: Float = 0, sides: Int = 12) {
        surface(sides, max(6, sides/2), color, finish) { a, t in
            let b = (t - 0.5) * 3.13
            return p + size * V(sin(a)*cos(b), sin(b), cos(a)*cos(b))
        }
    }

    // Sweep a tapered lock, seam, finger or strip along a cubic centre line.
    mutating func sweep(_ keys: [Ring], _ color: Int, _ finish: Float = 0,
                                axis: V = [0,0,1], flat: Float = 1, sides: Int = 8, steps: Int = 3) {
        let count = steps*(keys.count-1)
        var frames = [(V, V, V)]()
        var last = axis
        for i in 0...count {
            let p = Float(i)/Float(count)
            let c = Self.curve(keys,p)
            let q = Self.curve(keys,min(1,p+0.003)) - Self.curve(keys,max(0,p-0.003))
            let dir = simd_normalize(V(q.x,q.y,q.z))
            var across = simd_cross(dir,last)
            if simd_length_squared(across) < 0.0001 { across = simd_cross(dir, V(1,0,0)) }
            across = simd_normalize(across)
            last = simd_cross(across,dir)
            let radius = max(0.035,c.w)
            frames.append((V(c.x,c.y,c.z),across*radius,last*(radius*flat)))
        }
        surface(sides,count,color,finish) { a,t in
            let (c,u,v) = frames[Int((t*Float(count)).rounded())]
            return c + u*sin(a) + v*cos(a)
        }
    }

    mutating func rod(_ p: V, _ q: V, _ r: Float, _ c: Int, _ finish: Float = 0) {
        let axis: V = abs(p.z - q.z) > abs(p.y - q.y) ? [0,1,0] : [0,0,1]
        sweep([Ring(p,r),Ring(q,r)], c, finish, axis: axis, steps: 1)
    }

    // One unbroken surface from shoulder to wrist or hip to ankle.
    mutating func limb(_ rings: [Ring], length: Float, hinge: CompanionBone) {
        let start = vertices.count
        let leg = length == 36
        let width: Float = leg ? 0.85 : 0.8
        let upper = leg ? character.thighLength : character.upperArmLength
        let lower = leg ? character.shinLength : 25
        // Keep the three rings at the joint fixed. Distribute the added
        // length between the cuff and the bend, never through the joint.
        let profile = rings.map { ring -> Ring in
            let h = ring.x + length
            // The watch and palm have a shared socket independent of sleeve size.
            let wrist = !leg ? min(1,max(0,(-h-10)/11)) : 0
            let radius = width + (0.94-width)*wrist
            var point = ring * Ring(1,radius,radius,1)
            point.x -= (upper-length) * min(1,max(0,(-ring.x-12)/(length-17)))
            point.x -= (lower-length) * max(0,(-h-5)/(length-5))
            return point
        }
        // Subdivide only around the hinge. Sample the original contour,
        // preserving the cuff, watch and ankle sections exactly.
        var sections = [Ring]()
        for i in profile.indices {
            sections.append(profile[i])
            if i+1 < profile.count && abs(profile[i].x + upper) <= 7 {
                for step in 1...3 {
                    sections.append(Self.curve(profile,(Float(i)+Float(step)/4)/Float(profile.count-1)))
                }
            }
        }
        loft(sections, skin, 6, sides: 24, steps: 1)
        for i in start..<vertices.count {
            let h = vertices[i].position.y + upper
            if !leg && vertices[i].position.y > -12 {
                // Taper the cap inside the high sleeve, leaving the elbow untouched.
                let taper = max(0.46,1-(vertices[i].position.y+12)*0.054)
                vertices[i].position.x *= taper
                vertices[i].position.z *= taper
            }
            let reach: Float = leg ? 5.8 : 4.8
            if h >= reach { continue }
            vertices[i].position.y = h
            if h <= -reach {
                vertices[i].position.w = Float(hinge.rawValue + 3)
            } else {
                vertices[i].position.w = Float(hinge.rawValue + (h > 0 ? 0 : 2))
                vertices[i].secondary = [Float(hinge.rawValue + 1),1-abs(h)/reach]
            }
        }
    }

}
