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

    // Always the first two triangles, drawn separately for alpha blending.
    static let floorIndices: [UInt32] = [0,1,2, 1,2,3]
    let vertices: [Vertex]
    let equipmentStarts: [(bone: CompanionBone, index: Int)]
    let indices: [UInt32]
    let textures: [Data]

    init(character: CompanionCharacter, artwork: Data) throws {
        let builder = try CompanionMeshBuilder(character: character, artwork: artwork)
        vertices = builder.vertices
        equipmentStarts = builder.equipmentStarts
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
    var equipmentStarts: [(bone: CompanionBone, index: Int)] = []
    var indices = [UInt32]()
    var joint = CompanionBone.hips
    let character: CompanionCharacter
    let mint, piping, sole: Int
    let skin = 0xffded1, inset = 0x29263a
    let gold = 0xffce68, ocean = 0x326694, aqua = 0x48e5dc, indigo = 0x272547
    var textures = [Data]()

    init(character: CompanionCharacter, artwork: Data) throws {
        self.character = character
        mint = character == .feiyu ? 0xff9531 : 0xeffaff
        piping = character == .feiyu ? 0xfff2dc : 0xf3f7ff
        sole = character == .feiyu ? 0xdb3d28 : 0x393760
        // Include procedural clothing and equipment in the initial allocation.
        vertices.reserveCapacity(character == .feiyu ? 76_000 : 97_000)
        indices.reserveCapacity(character == .feiyu ? 435_000 : 540_000)
        // The floor fades to fully transparent beyond the contact areas.
        joint = .floor
        for i: Float in [-1,1] {
            for j: Float in [-1,1] {
                vertices.append(Vertex(position: [105*i,0,105*j,Float(joint.rawValue)],
                                       normal: [0,1,0,5], tint: .zero))
            }
        }
        indices += CompanionMesh.floorIndices
        try importAtelier(artwork)
        switch character {
        case .feiyu:
            featherCut()
            trackJacket()
        case .xinglan:
            navigatorAccessories()
            navigatorBelt()
        }
        for side: Float in [-1, 1] {
            legs(side)
            arms(side)
        }
        equipment()
    }
}
