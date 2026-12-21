import simd
import Foundation

extension CompanionMeshBuilder {
    mutating func trackJacket() {
        shortsYoke(0x38292b)
        // One continuous shell from hem to collar. Back and front depths
        // vary independently so the shoulder blades round into the waist.
        // Each section is (height, half width, back depth, front depth).
        let sections: [Ring] = [
            [5.08,13.92,9.22,9.18], [5.27,14.32,9.56,9.54], [6.7,13.97,9.28,9.29],
            [10,12.95,8.54,8.57], [13.7,11.44,7.36,7.68], [16.7,10.33,6.47,7.11],
            [19.2,9.97,6.14,7.18], [22.5,10.61,6.72,7.89], [25.7,11.73,7.83,9.52],
            [28.4,12.34,8.55,11.64], [30.7,12.66,8.91,12.03], [32.7,12.56,9.03,11.41],
            [35.3,12.72,8.82,9.56], [38.2,13.87,8.01,7.7], [40.61,14.46,7.03,6.64],
            [42.16,13.12,5.94,5.92], [43.12,9.35,5.1,5.4], [44.14,5.49,4.3,4.92],
            [45.61,4.47,3.69,4.74], [47.58,4.27,3.32,4.88], [48.64,4.28,3.24,5.02],
            [48.68,3.95,2.95,4.73]
        ]
        joint = .jacket
        let start = vertices.count
        surface(56,(sections.count-1)*3,0xfff2de,22) { angle, t in
            let r = Self.curve(sections,t)
            // Ease the waist and lower ribs out into the side panels,
            // preserving the fitted hem and the width at the collar.
            let ease = max(0,1-pow((r.x-24)/17,2))
            let x = sin(angle)*r.y*(1+0.075*ease), facing = cos(angle)
            // The front panel spans the chest. Keep the zipper on centre and
            // carry the volume towards the side seams before the armholes.
            let chest = max(0,1 - pow((r.x-30.6)/7.8,2))
            let bow = 4.64*chest*chest*(1-facing*facing)*facing
            let z = facing > 0 ? facing*r.w + bow : facing*r.z
            let opening = max(0,1-abs(x)*0.42)*max(0,(r.x-46)*0.81)
            return V(x,r.x - (facing > 0 ? opening : 0),z)
        }
        for i in start..<vertices.count {
            let p = vertices[i].position
            // Bake side weights and freedom of movement once. Keep the zip
            // and shoulders fixed, including the raised metal slider.
            let side = min(1,max(0,0.5+p.x/9))
            let loose = min(1,max(0,(21-p.y)/15))
            let opening = min(1,max(0,(abs(p.x)-0.55)/8))
            let zip = p.z > 0 ? opening*opening*(3-2*opening) : 1
            vertices[i].uv = [side,loose*loose*(3-2*loose)*zip]
            // Procedural fabric needs no vertex colour. Store the radial
            // direction for the cloth constraint in the same two channels.
            vertices[i].tint = SIMD4(V(simd_normalize(SIMD2(p.x,p.z)),0),0)
            if p.y < 10 {
                vertices[i].position.w = Float(CompanionBone.lumbar.rawValue)
                vertices[i].bind(.hips,(10-p.y)/7)
            } else if p.y < 27 {
                vertices[i].bind(.lumbar,(27-p.y)/17)
            } else if p.y > 32 {
                let sleeve = p.x < 0 ? CompanionBone.leftClavicle : .rightClavicle
                vertices[i].bind(sleeve,(abs(p.x)-5.6)/8.2 * min(1,(p.y-32)/6))
            }
        }
        // The zip teeth follow the torso in the fabric shader. Only the
        // raised slider and enamel tab sit in front of the cloth.
        oval([0,46.31,5.03],[0.61,0.9,0.54],gold,16,sides:18)
        let tab = vertices.count
        sweep([Ring(CompanionBone.zipperHinge,0.34),[0,45.53,5.4,0.46],[0,43.14,5.94,0.54],
               [0,42.88,6.1,0.25]],gold,16,flat:0.51,sides:12)
        sweep([[0,45.69,5.62,0.21],[0,44.71,5.88,0.35],[0,43.32,6.26,0.33],
               [0,43.06,6.32,0.07]],0x05776b,8,flat:0.39,sides:12)
        // Flag only the loose metal and enamel, leaving the slider fixed.
        for i in tab..<vertices.count { vertices[i].uv.y = 1 }
    }

    mutating func trackSleeve(_ s: Float) {
        let start = vertices.count
        loft([[-14.55,4.24,4.67,0],[-14.6,4.85,5.32,0],[-13.32,4.97,5.43,0],
              [-12.37,4.81,5.21,0],[-9.12,5.22,5.65,0],[-5.61,5.43,5.75,0],
              [-1.11,5.37,5.69,0],[1.66,4.99,5.4,0],[3.58,3.27,4.01,0],
              [4.38,1.78,2.52,0],[4.65,0.1,0.13,0]],0xfff3e2,24,sides:32,steps:3)
        let cap: CompanionBone = s < 0 ? .leftSleeveHead : .rightSleeveHead
        for i in start..<vertices.count {
            let p = vertices[i].position
            vertices[i].bind(cap,(p.y+8.5)/11)
            vertices[i].tint = SIMD4(V(simd_normalize(SIMD2(p.x,p.z)),0),s)
            let free = min(1,max(0,(-vertices[i].position.y-4)/10))
            vertices[i].uv = [s < 0 ? 0 : 1, free*free*(3-2*free)]
        }
        if s > 0 {
            joint = .rightForearm
            loft([[-23.61,3.1,3.27,0],[-23.49,3.44,3.56,0],[-20.38,3.61,3.84,0],
                  [-20.11,3.18,3.37,0]],inset,7,sides:24)
            loft([[-22.81,3.6,3.74,0],[-21.41,3.74,3.87,0]],sole,7,sides:24)
        }
    }

    mutating func ankleSock(_ s: Float) {
        joint = s < 0 ? .leftCalf : .rightCalf
        loft([[-44.5,3.14,3.31,0],[-39,3.36,3.6,-0.27],[-34.5,3.4,3.73,-0.51],
              [-33.82,3.52,3.81,-0.57],[-33.57,2.76,2.79,-0.58]],0x35262b,7,sides:24)
        loft([[-36.71,3.47,3.79,-0.4],[-36.01,3.52,3.87,-0.46]],sole,7,sides:24)
    }
}
