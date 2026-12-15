import simd
import Foundation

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
    enum ArtworkError: Error { case malformed }

    let vertices: [Vertex]
    let indices: [UInt32]
    let textures: [Data]

    init(character: CompanionCharacter, artwork: Data) throws {
        let builder = try CompanionMeshBuilder(character: character, artwork: artwork)
        vertices = builder.vertices
        indices = builder.indices
        textures = builder.textures
    }
}

// Only the construction phase mutates geometry. The renderer receives a frozen mesh.
struct CompanionMeshBuilder {
    typealias Vertex = CompanionMesh.Vertex
    typealias ArtworkError = CompanionMesh.ArtworkError
    typealias V = SIMD3<Float>
    typealias Ring = SIMD4<Float>
    var vertices = [Vertex]()
    var indices = [UInt32]()
    var joint = CompanionBone.hips
    let character: CompanionCharacter
    let star: Bool
    let skin, mint, teal, piping, sole: Int
    let dark = 0x3b3435, inset = 0x29263a, hair = 0x583528, lime = 0xd7f078
    let gold = 0xffce68, ocean = 0x326694, aqua = 0x48e5dc, indigo = 0x272547
    var textures = [Data]()

    init(character: CompanionCharacter, artwork: Data) throws {
        self.character = character
        star = character == .xinglan
        skin = star ? 0xffded1 : 0xffbf95
        mint = star ? 0xeffaff : 0x9fbfae
        teal = star ? indigo : 0x3c394c
        piping = star ? 0xf3f7ff : 0xfff2dc
        sole = star ? 0x393760 : 0x7da38f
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
            navigatorAccessories()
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
}
