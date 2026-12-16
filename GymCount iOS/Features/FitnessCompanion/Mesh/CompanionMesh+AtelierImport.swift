import simd
import Foundation

extension CompanionMeshBuilder {
    // XLS4 binds neck rings in rig space and keeps the collar on the chest.
    // Older meshes use a different neck pivot or painted eyes.
    // The artwork and the skin are bundled atomically, so a partial load
    // always falls back to the matching poster before creating GPU buffers.
    mutating func importAtelier(_ data: Data) throws {
        let bones: [CompanionBone] = [.head,.bob,.bun,.jacket,.neck,.lumbar,
                                      .leftClavicle,.rightClavicle,.leftArm,.rightArm]
        guard data.count >= 24, data.starts(with: "XLS4".utf8) else { throw ArtworkError.malformed }
        let start = vertices.count, indexStart = indices.count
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
            // Only retain the shared head and neck for Feiyu.
            // Remap indices while unpacking, before allocating the new locks.
            var remap = [UInt32](repeating: .max, count: character == .feiyu ? nv : 0)
            for i in stride(from: 24, to: faces, by: 28) {
                let joint = Int(bytes[i+24]), secondary = Int(bytes[i+25]), kind = bytes[i+9]
                guard joint < bones.count, secondary < bones.count, (10...18).contains(kind) || kind == 20
                else { throw ArtworkError.malformed }
                if character == .feiyu {
                    switch kind {
                    case 10, 13, 14, 20: break // head, eyes, lashes, mouth
                    case 11 where bytes[i+23] <= 64: break // ears, neck
                    default: continue
                    }
                    remap[(i-24)/28] = UInt32(vertices.count)
                }
                var p = V(fixed(i),fixed(i+2),fixed(i+4)) / 512
                if bones[joint] == .jacket && !(kind == 11 && bytes[i+23] == 0) {
                    // Clothing uses the illustrated proportions. Neck rings are already in rig space.
                    let neck = min(1,max(0,(p.y-40)/8))
                    let chest = min(1,max(0,(p.y-19)/10))
                    p.x *= 0.815 - chest*0.016 - neck*0.092
                    p.z *= 0.864 - neck*0.09
                }
                if bones[joint] == .leftArm || bones[joint] == .rightArm {
                    p *= V(0.735,0.875,0.78)
                }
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
            for i in stride(from: faces, to: imageOffset, by: 6) {
                let a = u16(i), b = u16(i+2), c = u16(i+4)
                guard a < nv, b < nv, c < nv else { throw ArtworkError.malformed }
                if remap.isEmpty {
                    indices.append(contentsOf: [UInt32(start+a),UInt32(start+b),UInt32(start+c)])
                } else {
                    // Every triangle belongs to one material. Never connect
                    // vertices from separate faces if the asset is malformed.
                    let kept = remap[a] != .max
                    guard (remap[b] != .max) == kept, (remap[c] != .max) == kept else {
                        throw ArtworkError.malformed
                    }
                    if kept { indices.append(contentsOf: [remap[a],remap[b],remap[c]]) }
                }
            }
            guard vertices.count > start, indices.count > indexStart else { throw ArtworkError.malformed }
            for size in sizes {
                textures.append(data.subdata(in: imageOffset..<(imageOffset+size)))
                imageOffset += size
            }
        }
    }
}
