import simd
import Foundation

// Xinglan • a coastal navigator. Hair, fasteners and fabric are solid geometry,
// so the silhouette and shadows follow the same pose as the training rig.
extension CompanionMeshBuilder {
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
