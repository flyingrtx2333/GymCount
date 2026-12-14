import simd
import Foundation

extension CompanionMeshBuilder {
    mutating func clothes() {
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
}
