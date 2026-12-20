import simd
import Foundation

extension CompanionMeshBuilder {
    // Closed elliptical sections. Index the colour along the lock, so the
    // painted shine, dark edges and amber tips follow the same spring as the mesh.
    private mutating func plume(_ path: [Ring], axis: V = [0,0,1], flat: Float = 0.43,
                                heat: Float = 0, motion: Float = 0.25) {
        let first = vertices.count
        let sides = 12
        sweep(path,0,21,axis:axis,flat:flat,sides:sides,steps:5)
        // Assign the whole strand to its tip, including the bangs which
        // cross the centre line. The raised tuft has a separate spring.
        let tip = path[path.count-1]
        let side = min(1,max(0,0.5+tip.x/6))
        let front = min(1,max(0,(tip.z+6)/10))
        let tuft = tip.y > 28
        let count = (vertices.count-first)/sides-1
        for index in first..<vertices.count {
            let i = index-first
            let u = Float(i%sides)*2 * .pi/Float(sides)
            // The first half follows the quicker fringe spring. Split the
            // final third by layer so neighbouring tips don't swing as a sheet.
            let along = Float(i/sides)/Float(count)
            let trailing = along*along*(0.76 + 0.22*motion)
            let blend = front + (1-front)*(1-trailing)*0.57
            vertices[index].uv = [side,tuft ? 2 : blend]
            vertices[index].tint = [sin(u),along,heat,motion]
        }
    }

    mutating func featherCut() {
        joint = .head
        // Set back only the hidden crown under the off-centre part. The
        // forehead and brow below the hairline retain their portrait curves.
        for index in vertices.indices where vertices[index].normal.w == 10 {
            let p = vertices[index].position
            let tuck = min(1,max(0,(p.y-19.32)/4.5))
            vertices[index].position.z -= 2.89*tuck*min(1,max(0,p.z/6))
        }
        // Scalp follows the parietal ridge. The hairline recedes at the
        // forehead and drops behind each ear. It is fixed to the skull.
        let cap = vertices.count
        surface(64,24,0,21) { a,t in
            let front = cos(a)
            let edge: Float = front < 0 ? 0.24*front-0.45 : 1.087*front-0.45
            let b = 1.56 + (edge-1.56)*(1-t)
            return [11.55*sin(a)*cos(b), 14.4+13.45*sin(b), 13.51*front*cos(b)-1.57]
        }
        for i in cap..<vertices.count { vertices[i].tint = [0,0,-0.32,0] }

        // The crown fans away from a part just to the wearer's left.
        for index in -7...7 {
            let a = Float(index)*0.245
            let s: Float = index < 0 ? -1 : 1
            let stagger = cos(Float(index)*4.1)
            let front = max(0,-cos(a))
            func p(_ turn: Float, _ y: Float, _ radius: Float, _ width: Float) -> Ring {
                let u = a+turn*s
                return [sin(u)*radius+max(0,1-radius/9),y,-cos(u)*radius*1.13-1.52,width]
            }
            let axis = V(sin(a)*0.34,1,-cos(a)*0.34)
            plume([p(-0.31,27.42,1.3,0.29),p(-0.31,26.7+0.59*stagger,6.1,1.86),
                   p(-0.17,22,9.83,2.56),
                   p(0.13,16.6+stagger,11.5,2.71),p(0.11,12.7+front*7,11.86,1.64),
                   p(-0.17,10.75+stagger*2.33+front*9,13.5+stagger,0.02)],
                  axis:axis,flat:0.54,heat:0.20*stagger,motion:0.49)
        }
        // Layered nape and ear-length outward flicks have their own weight.
        for index in -6...6 {
            let a = Float(index)*0.24
            let wave = sin(3.9*Float(index)+0.35)
            let rise = 3.4*abs(a)+wave
            let spin: Float = index < 0 ? -1 : 1
            func p(_ turn: Float, _ y: Float, _ radius: Float, _ width: Float) -> Ring {
                return [sin(a+turn*spin)*radius,y,-cos(a+turn*spin)*radius*1.06-2.15,width]
            }
            plume([p(-0.10,17,8.2,1.4),p(-0.09,12,10.1,2.65),p(0,7+0.48*rise,10.7,2.32),
                   p(0.02,3.8+0.7*rise,9.72,1.68),p(-0.14,1.14+rise,10.42+wave,0.025)],
                  axis:[sin(a),0,-cos(a)],flat:0.62,heat:0.83+0.17*wave,motion:0.91)
        }
        for s: Float in [-1,1] {
            let axis = V(0.78*s,0,0.63)
            // Slim cheek pieces curve towards the jaw. Keep the earlobe exposed.
            plume([[7*s,20,4,1.22],[8.7*s,15.2,4.35,1.58],[8.95*s,11.4,3.95,1.34],
                   [8.1*s,9,4.62,0.86],[6.31*s,7.63,5.8,0.02]],axis:axis,heat:0.24)
            plume([[8*s,17,3,1.48],[9.35*s,13.5,2.67,1.69],[9*s,11.8,2.12,1.17],
                   [8.7*s,9.3,3,0.02]],axis:axis)
            plume([[8*s,15,-3,1.94],[10*s,10,-4.37,2.46],[12*s,7,-3.23,1.71],
                   [12.2*s,4.91,-2.1,0.87],[11.22*s,3.51,-1,0.02]],axis:axis,heat:1,motion:0.94)
            plume([[8*s,13,-5,2.2],[9.7*s,7.55,-3.04,2.34],[8.54*s,4.2,-1,1.22],
                   [6.15*s,3.61,1.01,0.02]],axis:axis,heat:0.83,motion:0.68)
            for i: Float in [0,1,2] {
                let h = 2.66*i, d = 3.21*i
                plume([[7.74*s,21-h*0.74,5.7-d,1.23],[9.81*s,16.7-h,3.95-d,2.11],
                       [(11.9+i*0.58)*s,14.26-h,1.84-d,1.67],
                       [(14.01+i*0.55)*s,14.03-h,-0.78-d,0.85],
                       [(15.22+i*0.53)*s,15.22-h,-3-d,0.02]],
                      axis:[0.35*s,0,1],flat:0.54,heat:i*0.44,motion:0.51+i*0.15)
            }
            plume([[5*s,24.3,6,1.7],[8.28*s,21.8,6.52,2.21],[10.24*s,17.8,5.5,1.68],
                   [12.67*s,16.07,3,0.87],[14.2*s,16.75,0.46,0.02]],axis:axis)
        }
        // Counter-swept layers keep the rear silhouette broken in profile.
        for s: Float in [-1,1] {
            for i: Float in [0,1,2] {
                let h = 3.54*i, d = 3.37*i
                let axis = V(0.66*s,0.26,-0.74)
                plume([[3*s,26-h,-6,1.22],[8*s,23.61-h,-7.1,2.64],[11.17*s,20.2-h,-5.8,2.08],
                       [13.09*s,19.52-h,-4.16,1.11],[14*s,20.4-h,-3,0.02]],
                      axis:axis,flat:0.46,heat:0.18*i,motion:0.41)
                plume([[(7.4-i)*s,24-h,-8.74,1.31],[(8.76-i)*s,20.7-h,-11,2.63],
                       [(7.06-i)*s,16.2-h,-13.51,1.74],[(3.34-i)*s,14.33-h,-15.34,0.69],
                       [(1.32-i)*s,12.07-h,-15.62+d*0.31,0.028]],
                      axis:axis,heat:0.41+0.27*i,motion:0.62)
            }
        }
        fringeAndPin()
    }

    private mutating func fringeAndPin() {
        // Long off-centre bang, two swept wings and a single springy cowlick.
        plume([[1,26.5,0,0.62],[-4.2,25,6.8,3.5],[-7.4,21,7.51,3.41],
               [-9.1,17,5.4,2.41],[-11.12,15,3,0.02]],axis:[-0.43,0.83,0.81],flat:0.57)
        plume([[0.61,24.34,5,0.68],[-1.03,22,9.63,3.24],[-5,18,9.81,2.24],
               [-9.13,16.23,7.94,1.21],[-11.3,16.64,5.4,0.02]],flat:0.48)
        plume([[1,26,0,0.62],[-1,27.19,5,2.89],[-4,24,8.6,3.1],[-7.31,19.7,8.73,2.78],
               [-10,17.8,7.51,1.38],[-12.6,18.4,4,0.02]],axis:[0,1,0.54])
        plume([[1.21,26.12,2,0.7],[4.26,25.92,4.97,2.64],[7.12,22.86,7.66,2.06],
               [9.63,20.05,7.25,1.11],[12.71,20.68,4.04,0.018]],axis:[0.45,0.65,1],heat:0.24)
        plume([[1,26.45,1,0.7],[5.69,25.87,3.6,2.81],[8.81,22.16,4.68,2.82],
               [10.12,19.53,4.31,1.25],[12.91,19.32,2,0.03]],axis:[0.44,1,0.81])
        plume([[1.51,24.11,8.14,0.31],[3.65,23.32,9.56,1.37],[5.81,20.69,10.13,1.32],
               [7.04,17.57,9.53,0.83],[8.12,15.96,8.92,0.03]],axis:[0.36,0.11,1])
        plume([[3.6,25.1,4.1,1.3],[8.1,21.41,6,2.19],[11,17.88,3.11,1.84],
               [13.21,17,2,0.74],[14.15,17.87,1.2,0.024]],axis:[0.53,0.72,1],heat:0.29)
        plume([[2,24,4,1.19],[4.9,23.7,8,2.61],[6.88,20.1,9.03,2.34],[7.62,15.1,8.46,1.32],
               [7.39,11.34,7.61,0.02]],axis:[0.32,0.53,1])
        plume([[1.62,23.34,5.8,1.21],[3.88,24.45,7.07,1.2],[6.42,21.85,9.44,1.29],
               [8.65,17.05,8,0.82],[10.1,15.93,6.51,0.02]])
        plume([[2,24,4.24,0.6],[1.53,24.34,8.71,1.96],[-1.35,20.3,10.2,2.63],
               [-4.62,16.97,10.41,2.01],[-8.64,15.56,8.77,1.21],[-12.1,16.47,6.59,0.02]])
        plume([[0,23.6,8.72,1.13],[-2.3,20.6,10.36,1.37],[-4.4,17.03,10.49,1.22],
               [-7.81,14.67,8.7,0.64],[-10.67,14.7,7.01,0.02]],heat:0.45)
        plume([[1,25.22,6,0.93],[0.61,23.66,9.78,1.45],[-2.37,19.91,11.87,1.98],
               [-6.76,17.92,10.19,1.23],[-9.51,18.12,9.02,0.46],[-11.09,19.06,6.86,0.02]],
              axis:[0,0.32,1],flat:0.37,heat:0.34)
        plume([[2,24.25,7.88,0.73],[1.67,22.97,10.6,1.59],[0.97,18.81,11.31,1.79],
               [0.06,14.57,10.95,1.18],[-2.55,10.51,10.33,0.02]],motion:0.12)
        plume([[2,21.46,8.9,0.51],[2.28,18.88,11.24,0.69],[1.19,15.16,10.86,0.46],
               [-0.42,12.95,10.17,0.02]],heat:0.31,motion:0.12)
        plume([[1,26.53,2,0.34],[3.32,29.83,2.89,0.78],[2.15,31.81,3,0.51],
               [-1.57,32.4,2.4,0.24],[-5.3,30.38,1,0.02]],motion:0.98)
        plume([[-2,26.56,1,0.39],[-6.2,26.35,3.15,1.1],[-9.3,24.97,4.6,0.61],
               [-10.52,25.88,3.54,0.02]],axis:[0,0.38,1],motion:0.41)
        plume([[7.21,21.78,6,0.33],[9.03,19.8,7.08,0.51],[10.71,16.91,6,0.35],
               [12.13,15.34,5,0.02]],heat:0.45)
        // Three fluted gold feathers joined at one cabochon.
        let base = CompanionBone.featherPin
        let axis = V(-0.55,0,0.84)
        for i: Float in [0,1,2] {
            let tip = V(-6.42+1.51*i,0.72+i*3.16,-4.65+i*1.67)
            func key(_ t: Float, _ r: Float) -> Ring {
                Ring(base+tip*t+V(-0.19,-0.74,0.11)*sin(.pi*t),r)
            }
            let blade = [key(0,0.29),key(0.42,0.93),key(0.74,0.66),key(1,0.02)]
            let feather = vertices.count
            sweep(blade,gold,16,axis:axis,flat:0.29,sides:10,steps:5)
            sweep(blade.map { r in
                Ring(V(r.x,r.y,r.z)+axis*r.w*0.29,0.085*r.w)
            },0xffebaf,4,axis:axis,sides:6)
            // The inlaid vein and the blade bend together. Keep the jewel
            // at the root fixed, with a little more give on the longer tips.
            for j in feather..<vertices.count {
                let p = vertices[j].position
                let t = simd_dot(V(p.x,p.y,p.z)-base,tip)/simd_length_squared(tip)
                vertices[j].uv = [i*0.5,simd_smoothstep(0.12,1,t)]
            }
        }
        oval(base,[1.57,1.61,1.06],gold,16,sides:24)
        oval(base+axis*0.55,[1.16,1.15,0.86],0x006456,8,sides:22)
        oval(base+V(-0.18,0.37,1.28),[0.26,0.22,0.14],0xfffbc2,sides:10)
        for s: Float in [-1,1] {
            oval([s*9.83,8.36,-0.74],[0.31,0.38,0.36],gold,16)
            let hinge = CompanionBone.hoopHinge * V(s,1,1)
            let hoop = (0...16).map { i -> Ring in
                let a = Float(i) * .pi/8
                return Ring(hinge + V(s*0.68*sin(a),1.22*(cos(a)-1),0.64*sin(a)),0.152)
            }
            let ring = vertices.count
            sweep(hoop,gold,16,axis:[1,0,0],steps:1)
            for i in ring..<vertices.count { vertices[i].uv = [s,-1] }
        }
    }
}
