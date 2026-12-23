import simd
import Foundation

extension CompanionMeshBuilder {
    static let benchRadii = SIMD2<Float>(13.8,52)

    private mutating func beginProp(_ bone: CompanionBone) {
        equipmentStarts.append((bone, indices.count))
        joint = bone
    }

    mutating func equipment() {
        beginProp(.bottle)
        let color = character == .xinglan ? aqua : mint
        loft([[-8.4,0.1,0.1,0],[-8.3,2.9,2.9,0],[-7.7,3.3,3.3,0],
              [-5,3.28,3.28,0],[3,2.96,2.96,0],[6,3.3,3.3,0],[7.6,2.85,2.85,0],
              [8.3,1.82,1.82,0]],color,4,sides:20)
        rod([0,-7.46,0],[0,-6.72,0],3.36,piping,4)
        rod([0,7.55,0],[0,9.44,0],2.87,indigo,4)
        rod([0,9.35,0],[0,10,0],2.68,piping,4)
        rod([0,9.95,0],[0,12.5,0],1.12,color,4)
        beginProp(.clipboard)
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
        beginProp(.pen)
        loft([[0,0.07,0.07,0],[2,0.8,0.8,0],[2.6,0.8,0.8,0]],0xe3b668,4)
        rod([0,2.5,0],[0,19,0],0.8,0x332937,4)
        rod([0,17.6,0],[0,18.35,0],0.86,0xedca8b,4)
        for part in [CompanionBone.leftBell, .rightBell, .bar] {
            beginProp(part)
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
        beginProp(.bench)
        let rim = Self.benchRadii
        loft([[-4,11.7,51,0],[-3.9,13.3,rim.y,0],[-1,rim.x,rim.y,0],
              [0,12.8,51,0],[0.2,0.1,0.1,0]],0x39374c,sides:22)
        for z: Float in [-34,34] {
            rod([0,-4,z],[0,-35,z],2.3,0x41405a,4)
            rod([-16,-34,z],[16,-34,z],2.3,0x41405a,4)
            oval([0,-6,z],[2.52,2.2,2.52],mint)
        }
    }
}
