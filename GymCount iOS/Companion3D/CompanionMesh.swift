import simd
import Foundation

// One indexed mesh, one pose palette. Dimensions are in centimetres, +Y up, +Z forward.
enum CompanionBone: Int, CaseIterable {
    static let crown = SIMD3<Float>(0,37.61,0.69)
    case floor, hips, jacket, head, bob, bun, bench, bar
    case leftThigh, rightThigh, leftCalf, rightCalf, leftShoe, rightShoe
    case leftArm, rightArm, leftForearm, rightForearm, leftHand, rightHand
    case leftBell, rightBell, leftPalm, rightPalm
    // Ordered skin rings, from the upper segment to the transported lower segment.
    case leftKneeTop, leftKnee, leftKneeBase, leftShin
    case rightKneeTop, rightKnee, rightKneeBase, rightShin
    case leftElbowTop, leftElbow, leftElbowBase, leftRadius
    case rightElbowTop, rightElbow, rightElbowBase, rightRadius
    case leftWaist, leftYoke, leftPanel, leftFold
    case rightWaist, rightYoke, rightPanel, rightFold
    case lumbar, neck, leftClavicle, rightClavicle, leftToe, rightToe
    // Each open hand has five knuckles followed by the five distal links.
    case leftLittle, leftRing, leftMiddle, leftIndex, leftThumb
    case leftLittleTip, leftRingTip, leftMiddleTip, leftIndexTip, leftThumbTip
    case rightLittle, rightRing, rightMiddle, rightIndex, rightThumb
    case rightLittleTip, rightRingTip, rightMiddleTip, rightIndexTip, rightThumbTip
    case clipboard, pen
    // One more joint at the last crease of each long finger.
    case leftLittleEnd, leftRingEnd, leftMiddleEnd, leftIndexEnd
    case rightLittleEnd, rightRingEnd, rightMiddleEnd, rightIndexEnd
}

// Both the mesh and the pose solver use these rest-space knuckles. The thumb
// has only two phalanges. Its base is set into the side of the palm.
struct CompanionDigit {
    typealias V = SIMD3<Float>
    let root, middle, end: CompanionBone
    let base: V
    let first, second, length, radius: Float
    let thumb: Bool

    init(_ side: Float, _ index: Int) {
        thumb = index == 4
        let start = side < 0 ? CompanionBone.leftLittle : .rightLittle
        let last = side < 0 ? CompanionBone.leftLittleEnd : .rightLittleEnd
        root = CompanionBone(rawValue: start.rawValue + index)!
        middle = CompanionBone(rawValue: start.rawValue + index + 5)!
        end = thumb ? middle : CompanionBone(rawValue: last.rawValue + index)!
        let scale: Float = [0.74,0.94,1,0.93,0.82][index]
        first = 3.28 * scale
        second = 5.48 * scale
        length = (thumb ? 6.42 : 7.52) * scale
        radius = [0.78,0.87,0.9,0.87,1.06][index]
        let row: Float = [4.96,5.46,5.66,5.42,0][index]
        base = thumb ? V(2.45*side,-2.2,0.55) : V((Float(index)-1.5)*1.81*side,-row,0)
    }

    func along(_ distance: Float) -> V { base - V(0,distance,0) }
    var padRadius: Float { 0.76 * radius }
    var pad: V { along(length - padRadius) }
}

enum CompanionCharacter: String, CaseIterable, Sendable {
    case lili, xinglan

    var artworkName: String { self == .xinglan ? "StarCompanion-model" : "CompanionStudio-expressions" }

    #if os(macOS)
    // The command line checks run with the repository as working directory.
    func sourceArtwork() throws -> Data {
        let file = self == .xinglan ? "Xinglan.bin" : "expressions.png"
        return try Data(contentsOf: URL(fileURLWithPath: "GymCount iOS/TrainingArtwork.xcassets")
            .appendingPathComponent(artworkName + ".dataset").appendingPathComponent(file))
    }
    #endif

    var assetPrefix: String {
        switch self {
        case .lili: "TrainingCompanion"
        case .xinglan: "StarCompanion"
        }
    }
}

struct CompanionMesh {
    typealias V = SIMD3<Float>
    typealias Ring = SIMD4<Float>
    struct Vertex {
        var position: SIMD4<Float>
        var normal: SIMD4<Float>
        var tint: SIMD4<Float>
        var secondary = SIMD2<Float>.zero // bone index, weight in the same rest space

        var uv = SIMD2<Float>.zero

        mutating func bind(_ bone: CompanionBone, _ amount: Float) {
            let t = max(0,min(1,amount))
            secondary = [Float(bone.rawValue), t*t*(3-2*t)]
        }
    }
    private(set) var vertices = [Vertex]()
    private(set) var indices = [UInt32]()
    private var joint = CompanionBone.hips
    private let star: Bool
    private let skin, mint, teal, piping, sole: Int
    private let dark = 0x3b3435, inset = 0x29263a, hair = 0x583528, lime = 0xd7f078
    private let gold = 0xffce68, ocean = 0x326694, aqua = 0x48e5dc, indigo = 0x272547

    // XLS1 is exported by design/training-companion/Xinglan/export.py.
    // The artwork and the skin are bundled atomically, so a partial load
    // always falls back to the matching poster before creating GPU buffers.
    enum ArtworkError: Error { case malformed }
    private(set) var textures = [Data]()

    private mutating func importAtelier(_ data: Data) throws {
        let bones: [CompanionBone] = [.head,.bob,.bun,.jacket,.neck,.lumbar,
                                      .leftClavicle,.rightClavicle,.leftArm,.rightArm]
        guard data.count >= 24, data.starts(with: "XLS1".utf8) else { throw ArtworkError.malformed }
        let start = vertices.count
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func word(_ i: Int) -> Int { Int(bytes.loadUnaligned(fromByteOffset: i, as: UInt32.self)) }
            func u16(_ i: Int) -> Int { Int(bytes.loadUnaligned(fromByteOffset: i, as: UInt16.self)) }
            func fixed(_ i: Int) -> Float { Float(bytes.loadUnaligned(fromByteOffset: i, as: Int16.self)) }
            func snorm(_ i: Int) -> Float { Float(Int8(bitPattern: bytes[i])) / 127 }
            let nv = word(4), ni = word(8), sizes = [word(12),word(16),word(20)]
            let faces = 24 + 28*nv
            var imageOffset = faces + 2*ni
            guard (1...65535).contains(nv), ni > 0, ni.isMultiple(of: 3),
                  sizes.allSatisfy({ $0 > 0 }), imageOffset + sizes.reduce(0,+) == bytes.count
            else { throw ArtworkError.malformed }
            vertices.reserveCapacity(nv+42000)
            indices.reserveCapacity(ni+240000)
            for i in stride(from: 24, to: faces, by: 28) {
                let joint = Int(bytes[i+24]), secondary = Int(bytes[i+25]), kind = bytes[i+9]
                guard joint < bones.count, secondary < bones.count, (10...18).contains(kind)
                else { throw ArtworkError.malformed }
                let p = V(fixed(i),fixed(i+2),fixed(i+4)) / 512
                let n = V(snorm(i+6),snorm(i+7),snorm(i+8))
                let uv = SIMD2<Float>(Float(u16(i+10)),Float(u16(i+12))) / 65535
                let color = V(Float(bytes[i+20]),Float(bytes[i+21]),Float(bytes[i+22])) / 255
                let delta = V(fixed(i+14),fixed(i+16),fixed(i+18)) / 2048
                let detail = (kind == 13 || kind == 14) ? delta : color
                let v = Vertex(position: SIMD4(p,Float(bones[joint].rawValue)),normal: SIMD4(n,Float(kind)),
                               tint: SIMD4(detail,Float(bytes[i+23])/255),
                               secondary: [Float(bones[secondary].rawValue),Float(bytes[i+26])/255], uv: uv)
                vertices.append(v)
            }
            for i in stride(from: faces, to: imageOffset, by: 2) {
                let index = u16(i)
                guard index < nv else { throw ArtworkError.malformed }
                indices.append(UInt32(start+index))
            }
            for size in sizes {
                textures.append(data.subdata(in: imageOffset..<(imageOffset+size)))
                imageOffset += size
            }
        }
    }

    init(character: CompanionCharacter, artwork: Data) throws {
        star = character == .xinglan
        skin = star ? 0xffded1 : 0xffbf95
        mint = star ? 0xeffaff : 0x9fbfae
        teal = star ? indigo : 0x3c394c
        piping = star ? 0xf3f7ff : 0xfff2dc
        sole = star ? ocean : 0x7da38f
        vertices.reserveCapacity(56000)
        indices.reserveCapacity(300000)
        // The floor fades to fully transparent beyond the contact areas.
        joint = .floor
        for i: Float in [-1,1] {
            for j: Float in [-1,1] {
                vertices.append(Vertex(position: [105*i,0,105*j,Float(joint.rawValue)],
                                       normal: [0,1,0,5], tint: .zero))
            }
        }
        indices += [0,1,2, 1,2,3]
        if star {
            try importAtelier(artwork)
            navigatorBelt()
        } else {
            textures = [artwork]
            clothes()
            portrait()
            locks()
        }
        for side: Float in [-1, 1] {
            legs(side)
            arms(side)
        }
        equipment()
    }

    private func rgb(_ c: Int) -> V {
        V(Float(c >> 16), Float((c >> 8) & 255), Float(c & 255)) / 255
    }

    // Weld normals across each seam. Rings can be elliptical, bent or offset.
    private mutating func surface(_ columns: Int, _ rows: Int, _ color: Int, _ material: Float = 0, open: Bool = false,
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

    private static func curve(_ keys: [Ring], _ t: Float) -> Ring {
        let q = t * Float(keys.count - 1)
        let i = min(Int(q), keys.count - 2)
        let a = keys[max(i - 1, 0)], b = keys[i], c = keys[i + 1], d = keys[min(i + 2, keys.count - 1)]
        let f = q - Float(i), k = 1 - f
        let middle = b * (k*k*(1+2*f)) + c * (f*f*(1+2*k))
        return middle + ((c-a)*k - (d-b)*f) * (0.5*f*k)
    }

    // Each key is (height, half width, half depth, forward shift).
    private mutating func loft(_ keys: [Ring], _ color: Int, _ finish: Float = 0,
                               at origin: V = .zero, sides: Int = 16, steps: Int = 2) {
        surface(sides, (keys.count-1)*steps, color, finish) { a, t in
            let r = Self.curve(keys,t)
            return origin + V(sin(a)*max(0.04,r.y), r.x, cos(a)*max(0.04,r.z)+r.w)
        }
    }

    private mutating func oval(_ p: V, _ size: V, _ color: Int, _ finish: Float = 0, sides: Int = 12) {
        surface(sides, max(6, sides/2), color, finish) { a, t in
            let b = (t - 0.5) * 3.13
            return p + size * V(sin(a)*cos(b), sin(b), cos(a)*cos(b))
        }
    }

    // Sweep a tapered lock, seam, finger or strip along a cubic centre line.
    private mutating func sweep(_ keys: [Ring], _ color: Int, _ finish: Float = 0,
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

    private mutating func rod(_ p: V, _ q: V, _ r: Float, _ c: Int, _ finish: Float = 0) {
        let axis: V = abs(p.z - q.z) > abs(p.y - q.y) ? [0,1,0] : [0,0,1]
        sweep([Ring(p,r),Ring(q,r)], c, finish, axis: axis, steps: 1)
    }

    private mutating func clothes() {
        joint = .hips
        loft([[-9.9,1,2,0],[-7.3,8.31,5.21,-0.48],[-2,14.3,7.9,-0.44],
              [3.82,15.1,8.14,-0.14],[7.8,13.78,7.61,-0.27]],teal,7,sides:32)
        joint = .jacket
        let cloth: [Ring] = [
            [2.68,14.27,9.41,0],[3.81,17.61,11.04,-0.12],[7.72,16.98,10.73,-0.19],
            [8.62,18.36,11.43,-0.26],[10.22,18.46,11.64,-0.53],[12.77,16.69,10.73,-0.34],
            [14.35,17.29,11.22,-0.22],[18.88,15.91,10.42,-0.17],[23.5,16.77,11.71,0.67],
            [28.68,17.24,12.37,0.97],[34.9,17.23,11.67,0.64],[39.57,16.43,10.01,0.14],
            [42.96,13.74,8.45,0],[43.89,7.21,7.55,0],[43.6,0.36,0.36,0]
        ]
        let shirt = vertices.count
        surface(56,46,mint,2) { a,t in
            let r = Self.curve(cloth,t)
            let fold = exp(-0.009*(r.x-12)*(r.x-12))
            let drape = fold*(1.03*sin(3*a+0.25*r.x) + 0.51*sin(6*a-0.32*r.x))
            let hem = fold*(0.7*sin(a-0.32*r.x) + 0.54*cos(3*a+0.91))
            let collar = max(0, min(1, (r.x-33.6)/9.6)) * pow(max(0,cos(a)),9)
            return V(sin(a)*(r.y+drape),r.x+hem-7.02*collar,r.w+cos(a)*(r.z+drape))
        }
        for i in shirt..<vertices.count {
            let v = vertices[i].position
            if v.y < 25 {
                vertices[i].bind(.lumbar, (25-v.y)/17)
            } else {
                let strength = min((v.y-29)/11, (abs(v.x)-6)/10)
                vertices[i].bind(v.x < 0 ? .leftClavicle : .rightClavicle, strength)
            }
        }
        let neck = vertices.count
        loft([[34.91,3.41,5.64,1.5],[38.54,4.15,6.82,1.02],[42.6,5.31,6.55,0.22],
              [47,5.04,5.29,0.36],[56,5.68,5.82,0.34]],skin,6,sides:28)

        for i in neck..<vertices.count {
            vertices[i].bind(.neck, (vertices[i].position.y-40)/9)
        }

        // Fold the open collar around a V-shaped neck, with a rolled lip.
        func edge(_ a: Float, _ t: Float) -> V {
            let front = max(0,cos(a))
            let height = 41.61 - 8.72*pow(front,9) + t*(7.43 + 1.6*front)
            let radius = 9.52 + t*1.83 + 0.39*sin(t*Float.pi)
            return V(radius*sin(a),height,(radius-0.28)*cos(a)+3.88*pow(front,4))
        }
        let lip: Float = 0.52
        let inside = 0x81a690
        for layer in 0...1 {
            // The two end columns share a position at the bottom of the zip.
            surface(64,10,layer == 0 ? mint : inside,2,open:true) { a,t in
                let v = layer == 0 ? t : 1-t
                let gap = lip*v
                let angle = gap + a*(1-gap / .pi)
                var p = edge(angle,v)
                if layer == 1 { p -= V(sin(angle),0,cos(angle))*0.66 }
                return p
            }
        }
        let binding = (0...26).map { i -> Ring in
            let a = lip + Float(i)/26 * (2 * .pi - 2*lip)
            return Ring(edge(a,1.0)-V(sin(a),0,cos(a))*0.33,0.43)
        }
        sweep(binding,0xaac7b2,7,axis:[0,1,0],sides:10,steps:2)
        for s: Float in [-1,1] {
            let zip = (0...9).map { i -> Ring in
                let t = Float(i)/9
                return Ring(edge(s*lip*t,t) + V(0,0,0.21),0.29)
            }
            sweep(zip,0xfff8e7,4)
            let stripe = vertices.count
            sweep([[s*7.8,44.02,0,1.77],[s*12.71,43.54,0,1.85],[s*16.34,42.83,0,1.73]],
                  piping,7,axis:[0,1,0],flat:0.21)
            for i in stripe..<vertices.count {
                vertices[i].bind(s < 0 ? .leftClavicle : .rightClavicle, (abs(vertices[i].position.x)-6)/10)
            }
        }
        oval([0,34.02,13.18],[0.84,1.08,0.65],0xdbd9c8,4)
        sweep([[0,33.69,13.22,0.3],[0.02,32.69,13.86,0.68],[0.32,30.71,14.05,0.92],
               [0.4,30.18,14.12,0.17]],lime,4,flat:0.58,sides:12)
    }

    private mutating func portrait() {
        joint = .head
        // Build the silhouette first. The cheeks, eye sockets, nose and smile
        // have depth so the same face reads in profile and from below.
        let shape: [Ring] = [
            [0,0.11,0.14,7.72],[0.63,3.15,4.03,6.37],[2.29,6.4,7.78,3.89],
            [4.8,9.48,10.67,2.1],[7.9,11.73,12.83,0.95],[11.2,12.68,13.81,0.01],
            [15.8,12.97,14.69,-0.43],[21.7,13.79,15.11,-0.66],[26.9,13.54,14.14,-0.66],
            [31,11.74,12.4,-0.61],[34.1,7.53,8.48,-0.66],[35.8,0.06,0.08,-0.45]
        ]
        surface(120,116,skin,1) { a,t in
            let r = Self.curve(shape,t), x = sin(a)*r.y, y = r.x
            func bulge(_ cx: Float, _ cy: Float, _ w: Float, _ h: Float) -> Float {
                let dx = (abs(x)-cx)/w, dy = (y-cy)/h
                return exp(-dx*dx-dy*dy)
            }
            let nose = 2.55*bulge(0,11.34,1.95,1.76) + 0.51*bulge(0,13.48,1.66,3.18)
            let cheek = 0.96*bulge(7.4,10.77,3.95,3.51)
            let eyes = 0.57*bulge(6.22,16.61,2.96,2.04)-0.65*bulge(6.11,17.31,4.51,3.46)
            let lips = 0.38*bulge(0,6.6,3.82,1.71) - 0.39*bulge(4.62,8.1,1.01,1.38)
            let relief = max(0,cos(a))*(nose + cheek + eyes + lips)
            return V(x,y,r.w+r.z*cos(a)+relief)
        }
        for s: Float in [-1,1] {
            oval([s*13.36,13.26,-0.14],[3.25,4.61,2.65],skin,6,sides:22)
            oval([s*14.31,13.52,1.43],[1.74,2.98,1.09],0xe68f65,6,sides:20)
            oval([s*13.81,12.5,1.94],[1.04,1.56,0.82],skin,6,sides:16)
        }
    }

    private mutating func locks() {
        joint = .head
        // A soft centre-part crown, with a separate mass that swings below the ears.
        surface(56,24,hair,3) { a,t in
            let base = -0.42 + 0.92*cos(a)
            let phi = base+(1.564-base)*t
            let r = cos(phi)*(1 + 0.012*sin(13*a+2.1*phi))
            return V(16.9*sin(a)*r,19.9+18.38*sin(phi),-1.37+18.18*cos(a)*r)
        }
        joint = .bob
        loft([[-0.38,1,1,-7],[0.46,11,6.92,-7],[3.13,16.7,10.15,-7.4],[9.09,19,12.2,-8],
              [14.17,18.43,12.28,-7.22],[20.9,16.72,11.2,-6.38],[29,13.23,9.9,-5.4],
              [33.54,8.8,7.45,-3.51],[34,1,1,-2]],0x48271d,3,sides:42,steps:3)
        for s: Float in [-1,1] {
            for i in 0...3 {
                let k = Float(i)
                let w = 4.63-0.14*k
                sweep([[s*(2.6-k),35.35,-6.84,1.61],[s*(11.4-1.55*k),29.9,-5.9-2.84*k,4.85],
                       [s*(15.89-2.62*k),20.54,-4-4.29*k,4.47],
                       [s*(18.41-2.8*k),11.38,-3.86-4.54*k,w],
                       [s*(16.94-2.87*k),4.67,-3.09-3.48*k,w],
                       [s*(12.23-1.73*k),2.28,-2.28-2.9*k,3.44],
                       [s*(9.07-1.36*k),4.43,-1.22-2.76*k,0.53]],
                      i.isMultiple(of:2) ? 0x553023 : 0x4a2a20,3,axis:[s,0,0],flat:0.84,sides:16,steps:5)
            }
            sweep([[s*2.4,34.5,3.56,1.14],[s*10.93,30.4,4.9,5.32],
                   [s*15.38,23.17,3.77,4.93],[s*19.08,17.26,1.45,4.68],
                   [s*20.42,11.4,0.43,3.73],[s*18.17,6.42,1.29,2.61],[s*14.7,4.4,3.92,1.15],[s*12.21,6.7,3.98,0.17]],
                  0x61382a,3,flat:0.8,sides:18,steps:5)
            sweep([[s*11.8,26.4,6.69,1.27],[s*13.42,19.1,4.4,1.11],
                   [s*12.8,14.1,4.65,0.81],[s*13.82,10.23,5.05,0.68],
                   [s*13.36,7.17,6.18,0.17]],0x4f2c22,3,flat:0.64,steps:5)
        }

        // The nape overlaps the side locks across the centre part.
        for i in -1...1 {
            let k = Float(i)
            sweep([[1.4*k,35,-7,0.5],[3.4*k,30,-13.2,4.86],[3.5*k,23,-17.62,4.58],
                   [4.1*k-0.67,14,-19.43,4.24],[4.2*k,8,-19.11,4.4],
                   [4.16*k+1.14,3.93,-15.84,4.11],[3.55*k,3,-9.1,3.12],[k,6.82,-7,0.41]],
                  i == 0 ? 0x553021 : 0x4f2d20,3,axis:[0,0,-1],flat:0.71,sides:16,steps:5)
        }
        joint = .head
        // A single long swept fringe and a tucked right section.
        sweep([[4.84,31.14,8.48,2.32],[2.05,34.17,12.54,4.34],[-3.54,32.63,14.82,5.69],
               [-8.17,28.42,14.84,4.91],[-12.7,24.68,12.5,3.82],[-16.81,23.56,8.5,2.13],
               [-18.29,25.91,6.31,0.18]],0x60392b,3,flat:0.64,sides:24,steps:6)
        sweep([[4.09,31.22,10.61,0.58],[-0.29,30.77,15.44,2.27],[-2.74,26.67,16.51,2.17],
               [-6.5,22.93,15.46,1.55],[-11.44,21.9,12.79,0.62],[-14.18,23.22,10.58,0.051]],
              hair,3,flat:0.51,sides:16,steps:6)
        sweep([[4.48,33.91,7.72,1.96],[-1.77,36.1,8.64,4.28],[-8.1,34.67,9.48,4.82],
               [-13.68,29.48,8.64,4.83],[-16.33,23.11,6.82,3.06],[-18.01,19.67,4.67,1.32]],
              0x553025,3,flat:0.79,sides:18,steps:5)
        sweep([[4.39,30.13,11.59,1.98],[7.34,30.4,12.8,3.85],[10.77,27.75,12.21,4.17],
               [13.67,23.44,9.43,3.71],[15.08,20.11,6.46,2.21],[17.1,19.43,2.97,0.34]],
              0x593224,3,flat:0.78,sides:20,steps:5)
        sweep([[2.33,34.49,8.27,1.78],[7.24,34.36,9.33,4.96],[12.12,31.1,8.75,4.03],
               [15.78,24,6.29,3.72],[17.81,20.14,3.09,1.54]],
              0x583426,3,flat:0.91,sides:18,steps:5)
        // Wisps between the broad sweeps keep the hairline light in close-up.
        sweep([[2.56,30.6,12.9,0.1],[-0.72,27.94,16.26,0.52],[-2.64,24.52,17.19,0.47],
               [-6.48,21.91,16.18,0.33],[-11.44,22.65,13.31,0.17]],0x68402e,3,flat:0.65,steps:6)
        sweep([[1.67,34.74,14.9,0.12],[-4.53,32.82,18.66,0.34],[-9.16,28.63,17.69,0.42],
               [-15.04,24.55,13.15,0.34],[-18.14,25.08,8.31,0.08]],0x70432e,3,flat:0.55,steps:6)
        for s: Float in [-1,1] {
            sweep([[s*13.4,27.09,7.95,0.24],[s*15.72,22.6,8.23,0.82],[s*19.76,18.2,5.62,0.69],
                   [s*21.94,13.52,3.55,0.48],[s*21.08,9.19,2.8,0.09]],0x663727,3,flat:0.68,steps:5)
            sweep([[s*12.53,21.12,4.1,0.28],[s*12.77,16.17,5.86,0.46],[s*13.17,11.74,5.57,0.29],
                   [s*12.32,8.59,6.82,0.04]],0x674231,3,flat:0.7,steps:5)
        }
        for j: Float in [0,1] {
            let a: V = [11.12+j*1.79,24.9-j*1.89,15.36-j*1.08]
            let b: V = [14.69+j*1.72,27.98-j*1.87,11.27-j*0.94]
            sweep([Ring(a,0.81),Ring((a+b)*0.5+V(0.12,0.18,0.65),0.91),Ring(b,0.79)],0xffcf63,4,sides:12)
            oval(a,[0.82,0.82,0.82],0xffcf63,4)
            oval(b,[0.81,0.81,0.81],0xffcf63,4)
        }
        joint = .bun
        oval([0,6.14,-0.86],[8.92,6.47,7.38],hair,3,sides:32)
        for i in 0..<8 {
            let a = Float(i)*Float.pi/4
            func ring(_ radius: Float, _ h: Float, _ w: Float, _ roll: Float) -> Ring {
                [radius*sin(a+roll), h, radius*0.75*cos(a+roll)-0.97, w]
            }
            sweep([ring(3.31,2.78,1.97,0.44),ring(6.93,5.58,3.43,0.23),
                   ring(6.13,9.27,3.32,-0.1),ring(3.32,10.73+0.56*sin(a*2),3.04,-0.57),ring(0,10.93,1.9,-0.92)],
                  i.isMultiple(of:2) ? hair : 0x60392b,3,axis:[sin(a),0,cos(a)],flat:0.84,sides:14,steps:4)
        }
        surface(108,16,lime,7) { a,t in
            let b = t*2*Float.pi
            let r = 2.28+0.31*sin(13*a+1.0*b)
            let d = 5.78+r*cos(b)
            return V(sin(a)*d,1.53+r*sin(b),cos(a)*d)
        }
    }

    // One unbroken surface from shoulder to wrist or hip to ankle. The three
    // centre rings follow the bend, with normals computed before articulation.
    private mutating func limb(_ rings: [Ring], length: Float, hinge: CompanionBone) {
        let start = vertices.count
        let width: Float = star ? (length == 36 ? 1.058 : 1.006) : (length == 36 ? 1.107 : 1.087)
        loft(rings.map { $0 * Ring(1,width,width,1) }, skin, 6, sides: 24, steps: 1)
        for i in start..<vertices.count {
            let h = vertices[i].position.y + length
            if star && length == 25 && h > 13 {
                // Taper the cap inside the high sleeve, leaving the elbow untouched.
                let taper = max(0.46,1-(h-13.0)*0.054)
                vertices[i].position.x *= taper
                vertices[i].position.z *= taper
            }
            if h >= 5 { continue }
            let ring = h > 1 ? 0 : h > -1 ? 1 : h > -5 ? 2 : 3
            vertices[i].position.y = ring == 3 ? h : 0
            vertices[i].position.w = Float(hinge.rawValue + ring)
        }
    }

    // Panels meet along the centre seam at the waist. They gradually
    // transition to separate round openings that follow the thighs.
    private mutating func shorts(_ side: Float) {
        let start = vertices.count
        func cut(_ a: Float, _ t: Float) -> V {
            let x = sin(a), z = cos(a), u = side*x
            let hem = -15.51 + 6.81*pow(max(0,u),5.1) + 0.72*u + 0.79*z
            let noise = 0.56*sin(6*a + 1.33*t) + 0.36*sin(9*a - 1.31*t)
            let crease = noise*(0.2 + 0.54*t)
            let seam = max(0, min(1, (u+0.79)/1.79))
            let width = 15.12 + 5.11*sin(.pi*t*0.63)
            let depth = 8.13 + 3.99*sin(.pi*t*0.87)
            let rise = max(0,min(1,(t-0.44)/0.56))
            let blend = rise*rise*(3-2*rise)
            let hipX = side*(seam*width - 9.4)
            let hipZ = (depth+crease)*sqrt(max(0,1-seam*seam))*max(-1,min(1,z*2.16))
            let legX = x*(10.67-0.14*pow(max(0,-u),3)+crease)
            let legZ = z*(11.58+crease)
            return V(hipX+(legX-hipX)*blend,6.53+(hem-6.53)*t,hipZ+(legZ-hipZ)*blend-0.22)
        }
        surface(64,16,teal,7) { a,t in cut(a,1-t) }
        surface(64,7,piping,7) { a,t in
            let p = cut(a,1)
            let angle = Float.pi * (t - 0.5)
            return p + V(0.56*sin(a)*cos(angle),0.53*sin(angle),0.56*cos(a)*cos(angle))
        }
        let binding = (0...9).map { i -> Ring in
            let t = Float(i)/9
            let a = side*(.pi/2 - 0.22*(1-t))
            return Ring(cut(a,t),0.72)
        }
        sweep(binding,piping,7)
        let root: CompanionBone = side < 0 ? .leftWaist : .rightWaist
        for i in start..<vertices.count {
            let step = max(0, Int((5.5-vertices[i].position.y)/3.5))
            if step < 4 { vertices[i].position.w = Float(root.rawValue + step) }
        }
    }

    private mutating func legs(_ s: Float) {
        joint = s < 0 ? .leftThigh : .rightThigh
        limb([[-72,3.4,3.4,0],[-68,3.34,3.45,0],[-64,3.28,3.51,-0.3],[-60,3.72,4.0,-0.9],
              [-56,4.43,4.87,-1.18],[-52,5.21,5.58,-1.12],[-49,5.58,5.84,-0.9],
              [-46,5.64,5.76,-0.65],[-42,5.19,5.28,-0.35],[-39,4.94,5.22,-0.03],
              [-36,4.85,5.49,0.34],[-33,5.19,5.8,0.43],[-30,5.74,6.4,0.49],
              [-27,6.41,7.1,0.55],[-23,7.04,7.95,0.62],[-19,7.66,8.64,0.23],
              [-14,7.83,8.21,-0.21],[-10,7.24,7.43,-0.22],[-7,6.37,6.33,0],[-4,4.64,4.71,0],[-2,0.22,0.23,0]],
             length: 36, hinge: s < 0 ? .leftKneeTop : .rightKneeTop)
        if star {
            cyclingShorts(s)
            navigatorBoot(s)
        } else {
            shorts(s)
            joint = s < 0 ? .leftCalf : .rightCalf
            loft([[-36,4.07,4.16,0],[-30,4.17,4.32,-0.41],[-26.4,4.46,5.04,-0.82],
                  [-23,4.97,5.41,-0.99],[-21.66,5.23,5.7,-1],[-21.41,4.89,5.23,-1]],piping,7,sides:22)
            loft([[-24.74,4.89,5.41,-0.93],[-23.59,5.04,5.56,-0.97]],mint,7,sides:22)
        }
        joint = s < 0 ? .leftShoe : .rightShoe
        let shoe = vertices.count
        loft([[-7.2,0.3,2,4.1],[-7,4.6,10.3,4.35],[-6.55,5.49,11.7,4.65],[-5.25,5.58,12.1,4.5]],sole,sides:24)
        loft([[-6.31,5.43,11.81,4.6],[-5.6,5.78,12.07,4.6],[-3.77,5.76,11.98,4.6],
              [-2.61,5.56,11.78,4.6]],0xfff9eb,sides:26)
        loft([[-3.17,5.62,11.82,4.43],[-1.1,5.47,11.31,4.47],[0.71,5.06,9.74,3.12],
              [2.73,4.84,7.31,1.26],[4.65,4.59,5.31,-0.71],[4.9,3.56,4.27,-0.81]],piping,sides:26)
        loft([[1.1,5.09,8.16,1.77],[3.34,4.96,6.52,0.09],[5.02,4.53,5.77,-0.77],
              [5.88,4.02,5.09,-0.62],[5.68,3.68,4.41,-0.54]],0xfff1dd,sides:24)
        oval([0,2.56,5.94],[3.09,2.59,4.12],0xffebcd,sides:18)
        oval([0,5.44,4.76],[2.71,1.29,1.51],sole)
        for j: Float in [-1,1] {
            sweep([[4.34*j,2.09,-3.35,0.51],[5.29*j,0.6,0.2,0.97],[5.44*j,-1.2,4.11,1.14],
                   [4.58*j,0.41,7.11,0.93],[3.05*j,1.91,9.15,0.31]],sole)
            sweep([[5.07*j,-2.72,0.73,0.31],[5.61*j,-2.73,3.16,0.39],
                   [5.41*j,-2.83,7.26,0.39],[4.24*j,-2.76,11.49,0.14]],sole)
            sweep([[2.41*j,3.57,5.51,0.71],[3.31*j,2,7.41,0.67],
                   [3.18*j,0.33,10.56,0.52],[2.81*j,-0.44,12.21,0.06]],mint)
            sweep([[0,5,5.99,0.32],[2.83*j,6.7,6.51,0.4],[4.3*j,5.41,6.3,0.34],
                   [0,4.68,5.96,0.28],[3.24*j,2.22,7.09,0.23]],0xfff4e4)
        }
        for i: Float in [0,1,2,3] {
            let y = 5.35-i*1.17, z = 6+i*1.59
            sweep([[-3.12,y-1.77,z,0.35],[0,y,z+0.6,0.41],[3.12,y-1.77,z,0.36]],0xfffaef)
        }
        if star {
            // Tongue and angular gold eyestays match the trim on the socks.
            oval([0,4.97,5.63],[2.96,1.87,1.42],indigo,7,sides:16)
            for side: Float in [-1,1] {
                sweep([[5.18*side,0.2,-2,0.1],[5.48*side,0.82,3,0.29],
                       [4.46*side,2.56,7.29,0.31],[2.28*side,5.22,7.64,0.1]],gold,4)
            }
            compass([0,5.2,7.34],1.17)
        }
        for i in shoe..<vertices.count {
            vertices[i].bind(s < 0 ? .leftToe : .rightToe, (vertices[i].position.z-4.5)/6.5)
        }
    }

    static let dial = V(-5.38,-21.58,0.23)

    private mutating func arms(_ s: Float) {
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
            let dial = CompanionMesh.dial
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

    private mutating func equipment() {
        joint = .clipboard
        // A bevelled wooden back, paper on the side facing the writer.
        let bevel: [SIMD2<Float>] = [[0.01,-1],[0.965,-1],[1,-0.6],[1,0.6],[0.965,1],[0.01,1]]
        for paper in [false,true] {
            surface(48,bevel.count-1,paper ? 0xfff7df : 0xb87643) { a, t in
                let edge = bevel[Int((t * Float(bevel.count-1)).rounded())]
                func corner(_ x: Float) -> Float { copysign(pow(abs(x),0.14),x) }
                let size = edge.x * (paper ? 13 : 14)
                return V(size*corner(cos(a)),size*corner(sin(a)),paper ? -0.77+edge.y*0.15 : edge.y*0.62)
            }
        }
        rod([-4,13.8,0],[4,13.8,0],1.1,0xd7af76,4)
        for s: Float in [-1,1] { rod([s*4,13.8,0],[s*4,12.2,0.76],0.54,0xc39156,4) }
        joint = .pen
        loft([[0,0.07,0.07,0],[2,0.8,0.8,0],[2.6,0.8,0.8,0]],0xe3b668,4)
        rod([0,2.5,0],[0,19,0],0.8,0x332937,4)
        rod([0,17.6,0],[0,18.35,0],0.86,0xedca8b,4)
        for part in [CompanionBone.leftBell, .rightBell, .bar] {
            joint = part
            let bar = part == .bar
            let half: Float = bar ? 52 : 12.55
            let r: Float = bar ? 14.5 : 6.79
            rod([-half,0,0],[half,0,0],1.52,0x6b6866,4)
            for s: Float in [-1,1] {
                let x = s*(half-3.45)
                sweep([[x-3.96,0,0,0.32],[x-3.53,0,0,r*0.8],[x-2.58,0,0,r],
                       [x+2.58,0,0,r],[x+3.53,0,0,r*0.8],[x+3.96,0,0,0.32]],
                      0x4a4141,sides:26,steps:3)
                oval([x+s*3.73,0,0],[0.86,r*0.665,r*0.665],0xa4c799,sides:24)
            }
        }
        joint = .bench
        loft([[-4,11.7,51,0],[-3.9,13.3,52,0],[-1,13.8,52,0],[0,12.8,51,0],[0.2,0.1,0.1,0]],0x39374c,sides:22)
        for z: Float in [-34,34] {
            rod([0,-4,z],[0,-35,z],2.3,0x41405a,4)
            rod([-16,-34,z],[16,-34,z],2.3,0x41405a,4)
            oval([0,-6,z],[2.52,2.2,2.52],mint)
        }
    }
}

// Xinglan • a coastal navigator. Hair, fasteners and fabric are solid geometry,
// so the silhouette and shadows follow the same pose as the training rig.
private extension CompanionMesh {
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
        let profile: [Ring] = [[-16.4,8.96,9.9,0.12],[-15.7,9.06,9.93,0.13],
                               [-12,9.21,9.95,0],[-8,9.5,10.8,0],[-4,9.69,10.9,0],
                               [1,8.91,10.4,0],[4,7.3,9.6,0],[7.5,6.5,8.7,0]]
        loft(profile,indigo,7,sides:40,steps:3)
        for i in start..<vertices.count {
            vertices[i].bind(s < 0 ? .leftWaist : .rightWaist,(vertices[i].position.y+6)/11)
        }
        loft([[-16.56,9.05,9.97,0.14],[-16.03,9.17,10.05,0.14]],gold,4,sides:38)
        loft([[-15.9,9.18,10.03,0.14],[-14.69,9.27,10.09,0.14]],0x40406f,7,sides:38)
        for z: Float in [-1,1] {
            sweep([[s*3.5,-16.3,9.42*z,0.13],[s*5.3,-13.3,8.44*z,0.41],
                   [s*7.2,-10.2,6.65*z,0.37],[s*9.57,-5.2,1*z,0.05]],gold,4)
        }
    }

    mutating func navigatorBelt() {
        joint = .hips
        loft([[-9.8,1,2,0],[-6,10,7,-0.5],[-1,14.72,8.5,0],[7.9,15.4,9,0]],indigo,7,sides:32)
        joint = .lumbar
        loft([[1,16.4,10.4,0],[5,16.7,10.6,0],[10,14.8,9.6,0],[14,13.5,8.5,0],
              [18,12.6,8.45,0]],indigo,7,sides:40)
        loft([[8.1,15.92,10.28,0],[11.73,15.22,9.88,0],[12.12,14.78,9.67,0]],inset,7,sides:40)
        for y: Float in [8.2,11.9] {
            loft([[y-0.18,16.02,10.41,0],[y+0.19,16.02,10.41,0]],gold,4,sides:40)
        }
        compass([0,10.15,10.4],2.8)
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
                let theta = 0.13+u*1.86
                let reach = sin(min(1,v*1.45)*1.57)
                let x = sin(theta)*15.6
                let z = -cos(theta)*10.4
                let fold = v*(1.36*sin(17*u+1.1*v)-1.1)
                return V(side*(x+(row.x-x)*reach),8.5-v*row.w,z*(1+v*0.59)+fold-2.5*v)
            }
            for i in start..<vertices.count {
                let row = (i-start)/36, col = (i-start)%36
                let v = Float(side < 0 ? row : 28-row)/28
                let u = Float(col)/35
                let bottom = Self.curve(hem,u)
                vertices[i].bind(.hips,v*2.4)
                vertices[i].normal.w = 19
                vertices[i].tint.w = v
                let x = (1220+39*u)*(1-v)+bottom.y*v
                let y = 357+v*(bottom.z-357)
                vertices[i].uv = [x/1536,y/1024]
            }
        }
    }

    mutating func navigatorSleeve(_ s: Float) {
        // A gold cuff closes the puffed cap where it meets the upper arm.
        loft([[-14.8,5.4,5.88,0],[-14.2,5.75,6,0],[-12.2,5.88,6.3,0]],gold,4,sides:24)
        guard s > 0 else { return } // opposite wrist carries the watch
        joint = .rightForearm
        loft([[-23.9,3.34,3.58,0],[-18,4.11,4.28,-0.15],[-12,4.64,4.94,-0.21],
              [-11,4.88,5.04,0]],indigo,7,sides:24)
        for y: Float in [-23.9,-12] {
            let r: Float = y < -20 ? 3.69 : 5.09
            loft([[y,r,r+0.24,0],[y+0.71,r+0.13,r+0.29,0]],gold,4,sides:24)
        }
        compass([0,-16,4.38],1.73)
    }

    mutating func navigatorBoot(_ s: Float) {
        joint = s < 0 ? .leftCalf : .rightCalf
        loft([[-32,4.6,4.9,-0.94],[-23,5.4,5.87,-1],[-16,6.27,6.4,-1],[-11,6.52,6.71,-0.81],
              [-7.1,6.26,6.43,-0.44],[-6.2,5.76,5.96,-0.36]],indigo,7,sides:24)
        loft([[-8.7,6.55,6.9,-0.5],[-7.5,6.57,6.83,-0.5]],gold,4,sides:24)
        for side: Float in [-1,1] {
            sweep([[side*6.1,-8.2,1.47,0.16],[side*4.43,-9.4,4.19,0.24],
                   [side*2.15,-12.6,5.59,0.19],[0,-17,5.84,0.08]],gold,4)
            sweep([[side*2.8,-28,3.31,0.11],[side*1.51,-30,4.11,0.22],
                   [0,-33,4,0.12]],gold,4)
        }
        compass([0,-16.47,5.82],1.58)
    }
}
