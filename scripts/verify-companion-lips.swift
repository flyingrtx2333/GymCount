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
        let mesh = try CompanionMesh(character: .xinglan, artwork: Data(contentsOf: URL(fileURLWithPath: asset)))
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
        let options = MTLCompileOptions()
        options.preprocessorMacros = ["NAVIGATOR": NSNumber(value: 1)]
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
            out[id] = float4(portraitForm(v,p,d.turn),1);
        }
        """
        let library = try device.makeLibrary(source: source, options: options)
        let pipeline = try device.makeComputePipelineState(function: library.makeFunction(name: "lipPositions")!)
        let vertices = device.makeBuffer(bytes: pairs, length: pairs.count * MemoryLayout<Vertex>.stride)!
        let queue = device.makeCommandQueue()!
        var peak: Float = 0, corner: Float = 0, smallest = Float.infinity
        var depth = Float.infinity, profiles = 0
        var width = UInt32(pairs.count)
        // Batch a few degrees at once to bound the size of the constant buffer.
        let batch = 16
        for start in stride(from: -180, through: 180, by: batch) {
            var poses = [CompanionDynamics.Deformation]()
            for degree in start..<min(start + batch,181) {
                for step in 0...10 {
                    var state = CompanionDynamics.Deformation()
                    state.expression.x = 0.1496 + 0.8504 * Float(step)/10
                    state.orient(CompanionPose.y(Float(degree) * .pi / 180))
                    poses.append(state)
                }
            }
            let length = MemoryLayout<CompanionDynamics.Deformation>.stride * poses.count
            let input = device.makeBuffer(bytes: poses, length: length)!
            let count = poses.count * pairs.count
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
        print(profiles, "side views. Smallest depth step from lip to cheek", depth, "cm.")
        precondition(profiles == 22 && depth > 0, "Cheek folds back across the mouth corner")
        print("3971 poses. Maximum rim offset", peak, "cm. Corner gap", corner, "cm. Minimum opening", smallest, "cm.")
        precondition(peak < 0.001 && corner < 0.001 && smallest > 0, "Mouth rim detached or inverted")
    }
}
