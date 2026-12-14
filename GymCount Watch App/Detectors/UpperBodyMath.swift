import Foundation

func upperBodyDot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { a.x*b.x + a.y*b.y + a.z*b.z }
func upperBodyNorm(_ v: SIMD3<Double>) -> Double { sqrt(upperBodyDot(v, v)) }
func upperBodyAngle(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { acos(max(-1, min(1, upperBodyDot(a, b)))) }
