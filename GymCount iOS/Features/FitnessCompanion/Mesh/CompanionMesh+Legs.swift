import simd
import Foundation

extension CompanionMeshBuilder {
    mutating func shorts(_ side: Float) {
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

    mutating func legs(_ s: Float) {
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
              [-2.61,5.56,11.78,4.6]],star ? 0xd2d4ed : 0xfff9eb,sides:26)
        loft([[-3.17,5.62,11.82,4.43],[-1.1,5.47,11.31,4.47],[0.71,5.06,9.74,3.12],
              [2.73,4.84,7.31,1.26],[4.65,4.59,5.31,-0.71],[4.9,3.56,4.27,-0.81]],piping,sides:26)
        loft([[1.1,5.09,8.16,1.77],[3.34,4.96,6.52,0.09],[5.02,4.53,5.77,-0.77],
              [5.88,4.02,5.09,-0.62],[5.68,3.68,4.41,-0.54]],star ? indigo : 0xfff1dd,sides:24)
        oval([0,2.56,5.94],[3.09,2.59,4.12],star ? 0x575986 : 0xffebcd,sides:18)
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
            if star {
                // A low-profile trainer. Keep the sole and toe hinge on the ground.
                vertices[i].position.y = (vertices[i].position.y+7.2)*0.84-7.2
            }
            vertices[i].bind(s < 0 ? .leftToe : .rightToe, (vertices[i].position.z-4.5)/6.5)
        }
    }
}
