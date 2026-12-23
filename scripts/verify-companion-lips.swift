// Run ./scripts/check.sh companion on a Mac with Metal.
import Foundation
import Metal
import simd

@main enum VerifyCompanionLips {
    typealias Point = SIMD4<Float>
    typealias Vertex = CompanionMesh.Vertex

    static func main() throws {
        let asset = CommandLine.arguments.dropFirst().first
            ?? "GymCount iOS/TrainingArtwork.xcassets/StarCompanion-model.dataset/Xinglan.bin"
        let artwork = try Data(contentsOf: URL(fileURLWithPath: asset))
        for character in CompanionCharacter.allCases {
            print("Checking", character.rawValue)
            try verify(character, artwork: artwork)
        }
    }

    static func verifyTargets(_ renderer: CompanionRenderer) throws {
        let device = renderer.device
        let samples = renderer.samples
        func texture(_ format: MTLPixelFormat, size: Int, count: Int = 1, readback: Bool = false) -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: size, height: size, mipmapped: false)
            desc.textureType = count > 1 ? .type2DMultisample : .type2D
            desc.sampleCount = count
            desc.storageMode = readback ? .shared : .private
            desc.usage = .renderTarget
            return device.makeTexture(descriptor: desc)!
        }
        var targets = CompanionRenderTargets()
        let size = 512
        let output = texture(CompanionRenderer.format, size: size, readback: true)
        let pass = targets.pass(for: output, samples: samples)!
        let next = targets.pass(for: output, samples: samples)!
        precondition(pass.depthAttachment.texture === next.depthAttachment.texture)
        precondition(pass.colorAttachments[0].texture === next.colorAttachments[0].texture)
        let pose = CompanionPose(.rest, character: renderer.character, progress: 0, time: 4, orbit: 0.32)
        func render(_ descriptor: MTLRenderPassDescriptor) throws -> Data {
            let buffer = renderer.queue.makeCommandBuffer()!
            renderer.encode(pose, into: buffer, pass: descriptor)
            buffer.commit()
            buffer.waitUntilCompleted()
            if let error = buffer.error { throw error }
            var pixels = Data(count: size*size*4)
            pixels.withUnsafeMutableBytes {
                output.getBytes($0.baseAddress!, bytesPerRow: size*4, from: MTLRegionMake2D(0,0,size,size), mipmapLevel: 0)
            }
            return pixels
        }
        // Render the private reference first, then clear the output so a
        // missing resolve cannot pass by returning the previous frame.
        next.depthAttachment.texture = texture(.depth32Float, size: size, count: samples)
        if samples > 1 {
            next.colorAttachments[0].texture = texture(output.pixelFormat, size: size, count: samples)
        }
        let reference = try render(next)
        Data(count: reference.count).withUnsafeBytes {
            output.replace(region: MTLRegionMake2D(0,0,size,size), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: size*4)
        }
        let actual = try render(pass)
        precondition(actual.contains { $0 != 0 } && actual == reference)
        let small = texture(output.pixelFormat, size: 128)
        let single = targets.pass(for: small, samples: 1)!
        precondition(single.depthAttachment.texture?.width == 128 && single.depthAttachment.texture?.sampleCount == 1)
        precondition(single.colorAttachments[0].texture === small && single.colorAttachments[0].resolveTexture == nil)
        precondition(single.colorAttachments[0].storeAction == .store)
        print("PASS Metal attachment reuse, resize, single sample and identical resolved pixels")
    }

    // Measure the final vertices. An active spring alone cannot catch a
    // support plane that continues horizontally beyond the end of a bench.
    static func verifyDrape(_ panel: [Vertex], library: MTLLibrary, queue: MTLCommandQueue) throws {
        let device = queue.device
        let state = try device.makeComputePipelineState(function: library.makeFunction(name: "clothPositions")!)
        let input = device.makeBuffer(bytes: panel, length: panel.count * MemoryLayout<Vertex>.stride)!
        let output = device.makeBuffer(length: panel.count * MemoryLayout<Point>.stride, options: .storageModeShared)!
        let points = output.contents().bindMemory(to: Point.self, capacity: panel.count)
        let rim = CompanionMeshBuilder.benchRadii
        for move: CompanionPose.Move in [.idle,.rest,.squat,.split,.bench,.twist,.crunch] {
            var motion = CompanionDynamics()
            var drop: Float = 0, clearance: Float = .infinity, depth: Float = 0
            var chainClearance: Float = .infinity
            for frame in 0...168 {
                let time = Double(frame)/60
                var pose = CompanionPose.Preview.workout(move).sample(character: .xinglan, time: Float(time), orbit: 0)
                motion.apply(to: &pose, at: time)
                guard frame.isMultiple(of: 14) else { continue }
                let palette = pose.joints.map { matrix in
                    let rows = simd_transpose(matrix)
                    return simd_float3x4(rows.columns.0,rows.columns.1,rows.columns.2)
                }
                let command = queue.makeCommandBuffer()!
                let encoder = command.makeComputeCommandEncoder()!
                encoder.setComputePipelineState(state)
                encoder.setBuffer(input,offset: 0,index: 0)
                encoder.setBuffer(output,offset: 0,index: 1)
                encoder.setBytes(&pose.dynamics,length: MemoryLayout<CompanionDynamics.Deformation>.stride,index: 2)
                palette.withUnsafeBytes { encoder.setBytes($0.baseAddress!,length: $0.count,index: 3) }
                encoder.setBytes(&pose.clothSupport,length: MemoryLayout<Float>.size,index: 4)
                encoder.dispatchThreads(MTLSize(width: panel.count,height: 1,depth: 1),
                                        threadsPerThreadgroup: MTLSize(width: state.threadExecutionWidth,height: 1,depth: 1))
                encoder.endEncoding()
                command.commit()
                command.waitUntilCompleted()
                precondition(command.status == .completed)
                let seated = move == .rest || move == .bench
                let bench = seated ? simd_inverse(pose.joints[CompanionBone.bench.rawValue]) : matrix_identity_float4x4
                let belt = pose.joints[CompanionBone.lumbar.rawValue]
                let hip = pose.joints[CompanionBone.hips.rawValue].columns.3
                let knee = pose.joints[CompanionBone.rightCalf.rawValue].columns.3
                let leg = knee-pose.joints[CompanionBone.rightThigh.rawValue].columns.3
                let frontLeg = simd_inverse(pose.joints[CompanionBone.leftThigh.rawValue])
                var tails = SIMD2<Float>.zero
                for (i,v) in panel.enumerated() {
                    let p = points[i]
                    precondition(simd_length(p).isFinite && p.y >= 0, "Invalid \(move) panel")
                    if v.normal.w == 4 {
                        // At the bottom of a split squat the forward thigh
                        // used to swallow the centre of both chains.
                        let local = frontLeg*p
                        if local.y < -7 {
                            chainClearance = min(chainClearance,simd_length(SIMD2(local.x,local.z)))
                        }
                        continue
                    }
                    if v.tint.w == 0 {
                        let anchor = belt * Point(v.position.x,v.position.y,v.position.z,1)
                        precondition(simd_distance(p,anchor) < 0.001,"\(move) sash detached")
                    }
                    if move == .idle { depth = max(depth,hip.z-p.z) }
                    if move == .split && v.tint.z > 0 && v.tint.w > 0.3 {
                        let t = simd_clamp(simd_dot(knee-p,leg)/simd_length_squared(leg),0,1)
                        clearance = min(clearance,simd_length(p-knee+t*leg))
                    }
                    if seated {
                        let local = bench*p
                        if local.y < 0 {
                            let radius = simd_length(SIMD2(local.x,local.z)/rim)
                            precondition(radius >= 1,"\(move) cloth inside cushion \(local)")
                        }
                        let side = v.tint.z < 0 ? 0 : 1
                        tails[side] = max(tails[side],-local.y)
                    }
                }
                if seated {
                    precondition(tails.min() > 9,"\(move) floating hem \(tails)")
                    drop = max(drop,tails.max())
                }
            }
            if move == .idle {
                precondition(depth < 17, "Rigid flare behind the hips")
                print("PASS Metal standing panel depth", depth, "cm")
            } else if move == .split {
                precondition(clearance > 6, "Rear leg through the trailing panel")
                print("Split squat chain distance from thigh axis",chainClearance,"cm")
                precondition(chainClearance.isFinite && chainClearance > 8, "Chain inside raised thigh")
                print("PASS Metal split squat thigh clearance from axis", clearance, "cm")
            } else if drop > 0 {
                print("PASS Metal", move, "hem below the rim", drop, "cm")
            }
        }
    }

    static func verify(_ character: CompanionCharacter, artwork: Data) throws {
        let mesh = try CompanionMesh(character: character, artwork: artwork)
        // Omitted prop ranges must be rigid and bound to their own single joint.
        for (i, prop) in mesh.equipmentStarts.enumerated() {
            let end = i+1 < mesh.equipmentStarts.count ? mesh.equipmentStarts[i+1].index : mesh.indices.count
            precondition(prop.index % 3 == 0 && end > prop.index)
            for index in mesh.indices[prop.index..<end] {
                let vertex = mesh.vertices[Int(index)]
                precondition(vertex.position.w == Float(prop.bone.rawValue) && vertex.secondary.y == 0)
            }
        }
        print("PASS rigid prop triangles", (mesh.indices.count - mesh.equipmentStarts[0].index)/3)
        // The two surfaces have distinct vertices in the same mesh.
        // Match by rest position and row so an upper corner never matches a lower one.
        let lips = mesh.vertices.filter { $0.normal.w == 10 && $0.tint.y == 1 }
        let edges = mesh.vertices.filter { $0.normal.w == 20 && ($0.uv.y == 0 || $0.uv.y == 1) }
            .sorted { $0.uv.x == $1.uv.x ? $0.uv.y < $1.uv.y : $0.uv.x < $1.uv.x }
        precondition(edges.count == 34)
        var pairs = [Vertex]()
        for edge in edges {
            let same = lips.filter { $0.position == edge.position && $0.tint.z == edge.tint.z }
            guard let lip = same.first else { fatalError("Unmatched mouth rim at \(edge.uv)") }
            pairs += [lip, edge]
        }
        // In profile the upper rim continues onto the cheek. If the cheek
        // curls back across that arc, it hides the lifted corner of a smile.
        let rimCount = pairs.count
        var cheeks = [Range<Int>]()
        for side: Float in [-1, 1] {
            let corner = side < 0 ? edges[0] : edges[edges.count-2]
            let row = mesh.vertices.filter {
                $0.normal.w == 10 && $0.tint.z == 0 && $0.tint.y > 0 &&
                side * $0.position.x > abs(corner.position.x) && abs($0.position.y - corner.position.y) < 0.05
            }.sorted { abs($0.position.x) < abs($1.position.x) }
            precondition(row.count == 7, "Missing outer mouth loop")
            let start = pairs.count
            pairs.append(corner)
            pairs.append(contentsOf: row)
            cheeks.append(start..<pairs.count)
        }
        guard let device = MTLCreateSystemDefaultDevice() else {
            print("SKIP rendered lip checks. Metal is unavailable.")
            return
        }
        try verifyTargets(CompanionRenderer(device: device, artwork: artwork, character: character))
        if character == .xinglan {
            // Motion and orbit updates must not recreate the watch artwork.
            let queue = device.makeCommandQueue()!
            var cache = CompanionWatchFace.Cache()
            let time = Date(timeIntervalSince1970: 120)
            var live = CompanionWatchFace.preview
            let original = cache.display(live,at: time,queue: queue)!
            precondition(original.width == 176 && original.height == 215 && original.mipmapLevelCount > 1)
            precondition(cache.display(live,at: time+59,queue: queue) === original)
            live.count += 1
            live.total += 1
            let counted = cache.display(live,at: time+59,queue: queue)!
            precondition(counted !== original)
            precondition(cache.display(live,at: time+60,queue: queue) !== counted)
            func center(_ texture: MTLTexture) -> [UInt8] {
                var bytes = [UInt8](repeating: 0,count: 64*54*4)
                texture.getBytes(&bytes,bytesPerRow: 64*4,from: MTLRegionMake2D(56,80,64,54),mipmapLevel: 0)
                return bytes
            }
            precondition(center(counted) != center(original), "Watch count did not change")
            print("PASS watch screen pixels, texture reuse and minute rollover")
        }
        let options = MTLCompileOptions()
        options.preprocessorMacros = CompanionRenderer.shaderMacros(character)
        let source = CompanionRenderer.shaders + """

        kernel void lipPositions(device const Input *vertices [[buffer(0)]],
                                 device float4 *out [[buffer(1)]],
                                 constant Deformation *poses [[buffer(2)]],
                                 constant uint &stride [[buffer(3)]],
                                 uint id [[thread_position_in_grid]]) {
            Input v = vertices[id % stride];
            uint pose = id / stride;
            constant Deformation &d = poses[pose];
            float smile = float(pose % 11) / 10.;
            float4 params = float4(25,0,0,mix(.22,1.,smile));
            float4 motion = float4(.025,.06,smile,mix(.09,.88,smile));
            animate(v,d);
            float3 p = sculpt(v,params,motion,d);
            out[id] = float4(portraitForm(v,p,d),1);
        }
        kernel void clothPositions(device const Input *vertices [[buffer(0)]],
                                   device float4 *out [[buffer(1)]],
                                   constant Deformation &d [[buffer(2)]],
                                   constant float3x4 *bones [[buffer(3)]],
                                   constant float &support [[buffer(4)]],
                                   uint id [[thread_position_in_grid]]) {
            Input v = vertices[id];
            animate(v,d);
            float3 point = float4(v.position.xyz,1) * skin(v,bones);
            out[id] = float4(drape(point,v,support,bones),1);
        }
        """
        let library = try device.makeLibrary(source: source, options: options)
        let pipeline = try device.makeComputePipelineState(function: library.makeFunction(name: "lipPositions")!)
        let queue = device.makeCommandQueue()!
        func deform(_ samples: [Vertex], _ poses: [CompanionDynamics.Deformation]) -> [Point] {
            let vertices = device.makeBuffer(bytes: samples, length: samples.count * MemoryLayout<Vertex>.stride)!
            var width = UInt32(samples.count)
            let length = MemoryLayout<CompanionDynamics.Deformation>.stride * poses.count
            let input = device.makeBuffer(bytes: poses, length: length)!
            let count = poses.count * samples.count
            let result = device.makeBuffer(length: count * MemoryLayout<Point>.stride, options: .storageModeShared)!
            let command = queue.makeCommandBuffer()!
            let encoder = command.makeComputeCommandEncoder()!
            encoder.setComputePipelineState(pipeline)
            for (slot, buffer) in [vertices, result, input].enumerated() {
                encoder.setBuffer(buffer, offset: 0, index: slot)
            }
            encoder.setBytes(&width, length: MemoryLayout<UInt32>.size, index: 3)
            encoder.dispatchThreads(MTLSize(width: count,height: 1,depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: pipeline.threadExecutionWidth,height: 1,depth: 1))
            encoder.endEncoding()
            command.commit()
            command.waitUntilCompleted()
            precondition(command.status == .completed, "Metal failed to evaluate the posed lip vertices")
            let points = result.contents().bindMemory(to: Point.self, capacity: count)
            return Array(UnsafeBufferPointer(start: points, count: count))
        }

        // Exercise the shipping Metal function, including the CPU/GPU
        // uniform layout. The simulation alone cannot detect a lost binding.
        var impulse = CompanionDynamics.Deformation()
        let push = Point(0.83,0.2,0.47,0.58)
        impulse.fall = push
        impulse.ends = push*2
        impulse.leftLock = push
        impulse.rightLock = push
        impulse.leftCurl = push
        impulse.rightCurl = push
        impulse.leftHem = push
        impulse.rightHem = push
        impulse.leftSleeve = push
        impulse.rightSleeve = push
        impulse.mantle = push
        impulse.tips = push*2.6
        impulse.hairpin = push
        impulse.tab = push*1.7
        impulse.leftCharm = push
        impulse.rightCharm = push
        func check(_ material: Float, _ group: String, bone: CompanionBone? = nil, pin: (Vertex) -> Bool) {
            let vertices = mesh.vertices.filter { vertex in
                vertex.normal.w == material && (bone.map { vertex.position.w == Float($0.rawValue) } ?? true)
            }
            precondition(!vertices.isEmpty)
            let points = deform(vertices,[.init(),impulse])
            var anchors = 0, moving = 0
            for i in vertices.indices {
                let delta = simd_distance(points[i],points[i+vertices.count])
                precondition(delta.isFinite && delta < 4, group)
                if pin(vertices[i]) {
                    precondition(delta < 0.0001, "Loose anchor on " + group)
                    anchors += 1
                } else if delta > 0.05 {
                    moving += 1
                }
            }
            precondition(anchors > 10 && moving > 50, "Inactive or unpinned " + group)
            print("PASS Metal", group, "anchored", anchors, "moving", moving)
        }
        if character == .xinglan {
            check(12,"ponytail and fringe") { $0.tint.w > 0.62 }
            check(15,"sleeves and mantle") { $0.tint.w < 0.1 }
            check(19,"panels") { $0.tint.w == 0 }
            for metal: Float in [11,16] {
                check(metal,"ribbons and trim",bone:.head) { $0.position.y >= 21.1 || $0.tint.w <= 0.9 }
            }
            check(4,"sash chains",bone:.lumbar) { $0.uv.y == 0 }
            let cloth = mesh.vertices.filter {
                $0.normal.w == 19 || ($0.normal.w == 4 && $0.position.w == Float(CompanionBone.lumbar.rawValue)
                                      && $0.position.x < 0 && $0.uv.y > 0.99)
            }
            try verifyDrape(cloth, library: library, queue: queue)
        } else {
            let hoop = simd_quatf(angle:0.31,axis:SIMD3<Float>(1,0,0))
            let pull = simd_quatf(angle:0.24,axis:SIMD3<Float>(0,0,1))
            impulse.leftCharm = hoop.vector
            impulse.rightCharm = hoop.inverse.vector
            impulse.tab = pull.vector
            check(21,"short hair") { $0.tint.w == 0 || $0.tint.y == 0 }
            check(22,"jacket") { $0.uv.y == 0 }
            check(24,"short sleeves") { $0.uv.y == 0 }
            check(16,"ear studs and hairpin",bone:.head) { $0.uv.y == 0 }
            check(16,"zip slider",bone:.jacket) { $0.uv.y == 0 }
            // Verify the actual pivot and rotation, including the small
            // enamel insert. Incorrect origins stretch or detach the trim.
            func rigid(_ pin: SIMD3<Float>, _ q: simd_quatf, _ samples: [Vertex]) {
                precondition(!samples.isEmpty)
                let points = deform(samples,[.init(),impulse])
                for i in samples.indices {
                    let p = points[i], r = points[i+samples.count]
                    let expected = pin + q.act(SIMD3(p.x,p.y,p.z)-pin)
                    precondition(simd_distance(expected,SIMD3(r.x,r.y,r.z)) < 0.0001)
                }
            }
            for side: Float in [-1,1] {
                rigid(CompanionBone.hoopHinge * SIMD3(side,1,1), side < 0 ? hoop : hoop.inverse,
                      mesh.vertices.filter { $0.normal.w == 16 && $0.uv == [side,-1] })
            }
            for material: Float in [8,16] {
                rigid(CompanionBone.zipperHinge,pull,mesh.vertices.filter {
                    $0.position.w == Float(CompanionBone.jacket.rawValue) && $0.normal.w == material && $0.uv.y == 1
                })
            }
            for material: Float in [4,16] {
                let plumes = mesh.vertices.filter {
                    $0.position.w == Float(CompanionBone.head.rawValue) && $0.normal.w == material && $0.uv.y > 0.9
                }
                precondition(!plumes.isEmpty)
                let points = deform(plumes,[.init(),impulse])
                precondition(plumes.indices.allSatisfy { simd_distance(points[$0],points[$0+plumes.count]) > 0.5 })
            }
        }

        var peak: Float = 0, corner: Float = 0, smallest = Float.infinity
        var depth = Float.infinity, profiles = 0
        var glances = [(simd_float4x4, CompanionDynamics.Deformation, SIMD2<Float>)]()
        var shortestHalf: Float = 1, deepestBow: Float = 0
        // Batch a few degrees at once to bound the size of the constant buffer.
        let batch = 65536 / (11 * MemoryLayout<CompanionDynamics.Deformation>.stride)
        var views = (-180...180).map { CompanionPose.y(Float($0) * .pi / 180) }
        // Follow the wrist glance from both sides. The tilted jaw must leave
        // the lip seam welded even when the expression opens the mouth.
        for pitch: Float in [15, 20, 27] {
            for yaw: Float in [-45, -35, -25, 0, 25, 35, 45] {
                views.append(CompanionPose.x(pitch * .pi / 180) * CompanionPose.y(yaw * .pi / 180))
            }
        }
        for batchStart in stride(from: 0, to: views.count, by: batch) {
            var poses = [CompanionDynamics.Deformation]()
            for view in views[batchStart..<min(batchStart + batch, views.count)] {
                for step in 0...10 {
                    var state = CompanionDynamics.Deformation()
                    state.expression.x = 0.1496 + 0.8504 * Float(step)/10
                    state.orient(view)
                    poses.append(state)
                }
            }
            let points = deform(pairs, poses)
            for (index, pose) in poses.enumerated() {
                let start = index * pairs.count
                for col in stride(from: 0, to: rimCount, by: 4) {
                    let i = start + col
                    for j in i...(i + 3) { precondition(simd_length(points[j]).isFinite && points[j].w == 1) }
                    peak = max(peak, simd_distance(points[i], points[i + 1]), simd_distance(points[i + 2], points[i + 3]))
                    if col == 0 || col == rimCount - 4 {
                        corner = max(corner, simd_distance(points[i], points[i + 2]))
                    } else {
                        smallest = min(smallest, points[i].y - points[i + 2].y)
                    }
                }
                // A welded seam can still look crooked in a downward glance.
                // Measure the projected centre relative to the corner chord, so
                // head roll and zoom do not count against a soft smile.
                if index.isMultiple(of: 11), pose.viewAxis.y > 0.3, (0.32...0.57).contains(abs(pose.viewAxis.x)) {
                    let view = views[batchStart + index / 11]
                    func project(_ offset: Int) -> SIMD2<Float> {
                        let i = start + offset
                        let p = view * ((points[i] + points[i + 2]) * 0.5)
                        return SIMD2(p.x, p.y)
                    }
                    let left = project(0)
                    let chord = project(rimCount - 4) - left
                    let centre = project((rimCount - 4) / 2) - left
                    let widthSquared = simd_length_squared(chord)
                    precondition(widthSquared > 0)
                    let fraction = simd_dot(centre, chord) / widthSquared
                    let lift = simd_dot(centre, SIMD2(chord.y, -chord.x)) / widthSquared
                    shortestHalf = min(shortestHalf, fraction, 1 - fraction)
                    deepestBow = max(deepestBow, lift)
                    glances.append((view, pose, left + centre))
                }
                // At ±90 degrees the screen's horizontal axis is head depth.
                guard abs(pose.viewAxis.x) > 0.99999 else { continue }
                let cheek = cheeks[pose.viewAxis.x < 0 ? 0 : 1]
                for col in cheek.dropFirst() {
                    let step = points[start + col - 1].z - points[start + col].z
                    precondition(step.isFinite)
                    depth = min(depth, step)
                }
                profiles += 1
            }
        }
        print(glances.count, "glances. Shortest projected half", shortestHalf, "deepest bow", deepestBow, "of lip width.")
        precondition(glances.count == 8 && shortestHalf > 0.39 && deepestBow < 0.18,
                     "Far corner collapsed or smile hooked during a downward glance")
        // Keep the 16k skin vertices out of the large expression sweep.
        // Each isolated dispatch uses step zero, the same soft smile as above.
        let ids = mesh.vertices.indices.filter { mesh.vertices[$0].normal.w == 10 }
        let skin = ids.map { mesh.vertices[$0] }
        let index = Dictionary(uniqueKeysWithValues: ids.enumerated().map { (UInt32($0.element), $0.offset) })
        let triangles = mesh.indices.compactMap { index[$0] }
        precondition(triangles.count.isMultiple(of: 3))
        var inset: Float = 0
        for (view, pose, mouth) in glances {
            let projected = deform(skin, [pose]).map { view * $0 }
            let halves = mouthSection(projected, triangles, mouth)
            // Head-local cm at the four pitch/yaw pairs above, with
            // no camera roll. Check both halves, including mirrored turns.
            let near = pose.viewAxis.x > 0 ? halves.y : halves.x
            let far = pose.viewAxis.x > 0 ? halves.x : halves.y
            let strongTurn = abs(pose.viewAxis.x) > 0.46  // 35° versus 25°
            let nearRange: ClosedRange<Float> = strongTurn ? 7.8...9.0 : 6.0...7.2
            let farRange: ClosedRange<Float> = strongTurn ? 1.7...2.9 : 2.8...4.1
            precondition(nearRange.contains(near) && farRange.contains(far),
                         "Cheek volume at smile height changed at \(pose.viewAxis), near \(near), far \(far)")
            for side: Float in [-1, 1] {
                inset = max(inset, jawInset(projected, triangles, side))
            }
        }
        print("Largest inward deviation along the projected jaw", inset, "cm.")
        precondition(inset < 0.045, "Kink in the cheek-to-chin arc during a downward glance")
        print(profiles, "side views. Smallest depth step from lip to cheek", depth, "cm.")
        precondition(profiles == 22 && depth > 0, "Cheek folds back across the mouth corner")
        print(views.count * 11, "poses. Maximum rim offset", peak, "cm. Corner gap", corner, "cm. Minimum opening", smallest, "cm.")
        precondition(peak < 0.001 && corner < 0.001 && smallest > 0, "Mouth rim detached or inverted")
    }

    // Sample the actual silhouette through the soft smile. A smooth
    // jaw can still be too narrow or drift to one side of the mouth.
    static func mouthSection(_ face: [Point], _ triangles: [Int], _ mouth: SIMD2<Float>) -> SIMD2<Float> {
        var left = Float.infinity, right = -Float.infinity
        for i in triangles.indices {
            let a = face[triangles[i]], b = face[triangles[i % 3 == 2 ? i - 2 : i + 1]]
            guard (a.y < mouth.y) != (b.y < mouth.y) else { continue }
            let x = a.x + (b.x - a.x) * ((mouth.y - a.y) / (b.y - a.y))
            left = min(left, x)
            right = max(right, x)
        }
        return SIMD2(mouth.x - left, right - mouth.x)
    }

    // Slice the actual triangles along each diagonal from chin to cheek.
    // A convex outline stays outside the chord joining two neighbours.
    static func jawInset(_ face: [Point], _ triangles: [Int], _ side: Float) -> Float {
        let chin = face.min { $0.y < $1.y }!
        let step: Float = 0.15 // cm
        let diagonal: Float = 1 / sqrt(2)
        let section = face.map { point -> SIMD2<Float> in
            let x = side * (point.x - chin.x), y = point.y - chin.y
            return SIMD2((y + x) * diagonal / step, (y - x) * diagonal)
        }
        var edge = [Float](repeating: .infinity, count: 65)
        for i in triangles.indices {
            let next = i % 3 == 2 ? i - 2 : i + 1
            let a = section[triangles[i]], b = section[triangles[next]]
            if a.x == b.x { continue }
            let lo = max(0, Int(ceil(min(a.x, b.x))))
            let hi = min(edge.count - 1, Int(floor(max(a.x, b.x))))
            if lo > hi { continue }
            for j in lo...hi {
                let t = (Float(j) - a.x) / (b.x - a.x)
                edge[j] = min(edge[j], a.y + (b.y - a.y) * t)
            }
        }
        precondition(edge.allSatisfy(\.isFinite), "Incomplete jaw silhouette")
        let radius = 7 // A 2.1 cm chord spans several edge loops.
        var inset: Float = 0
        for i in radius..<(edge.count - radius) {
            let chord = (edge[i - radius] + edge[i + radius]) * 0.5
            inset = max(inset, edge[i] - chord)
        }
        return inset
    }
}
