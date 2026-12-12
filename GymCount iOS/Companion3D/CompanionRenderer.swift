#if GYMCOUNT_SYNC
import MetalKit
import simd

/// Geometry, textures and the pipeline are immutable and shared by the card and detail view.
final class CompanionRenderer: @unchecked Sendable {
    static let format = MTLPixelFormat.bgra8Unorm
    let device: MTLDevice
    let samples: Int
    let queue: MTLCommandQueue
    private let vertices, indices: MTLBuffer
    private let count: Int
    private let depth: MTLDepthStencilState
    private let pipeline, caster: MTLRenderPipelineState
    private let face, shadow: MTLTexture

    enum Failure: Error { case allocation }

    init(device: MTLDevice, faceData: Data) throws {
        self.device = device
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        self.samples = samples
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true]
        face = try loader.newTexture(data: faceData, options: options)
        let lib = try device.makeLibrary(source: Self.shaders, options: nil)
        let description = MTLRenderPipelineDescriptor()
        description.vertexFunction = lib.makeFunction(name: "poseVertex")
        description.fragmentFunction = lib.makeFunction(name: "shadeFigure")
        let output = description.colorAttachments[0]!
        output.pixelFormat = Self.format
        output.isBlendingEnabled = true
        output.sourceRGBBlendFactor = .sourceAlpha
        output.destinationRGBBlendFactor = .oneMinusSourceAlpha
        output.sourceAlphaBlendFactor = .one
        output.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        description.depthAttachmentPixelFormat = .depth32Float
        description.rasterSampleCount = samples
        pipeline = try device.makeRenderPipelineState(descriptor: description)
        // Only depth is needed for self-shadowing. Both views use the same
        // serial command queue, so the texture can be reused across frames.
        let light = MTLRenderPipelineDescriptor()
        light.depthAttachmentPixelFormat = .depth32Float
        light.vertexFunction = lib.makeFunction(name: "shadowVertex")
        caster = try device.makeRenderPipelineState(descriptor: light)
        let map = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: 640, height: 640, mipmapped: false
        )
        map.storageMode = .private
        map.usage = [.shaderRead, .renderTarget]
        guard let texture = device.makeTexture(descriptor: map) else { throw Failure.allocation }
        shadow = texture
        let depthInfo = MTLDepthStencilDescriptor()
        depthInfo.depthCompareFunction = .less
        depthInfo.isDepthWriteEnabled = true
        let mesh = CompanionMesh()
        precondition(CompanionBone.allCases.count * MemoryLayout<simd_float3x4>.stride < 4096)
        guard let queue = device.makeCommandQueue(), let depth = device.makeDepthStencilState(descriptor: depthInfo),
              let vb = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * MemoryLayout<CompanionMesh.Vertex>.stride),
              let ib = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * MemoryLayout<UInt32>.stride)
        else { throw Failure.allocation }
        self.queue = queue
        self.depth = depth
        vertices = vb
        indices = ib
        count = mesh.indices.count
    }

    func encode(_ pose: CompanionPose, into buffer: MTLCommandBuffer, pass: MTLRenderPassDescriptor) {
        let lightPass = MTLRenderPassDescriptor()
        lightPass.depthAttachment.texture = shadow
        lightPass.depthAttachment.loadAction = .clear
        lightPass.depthAttachment.clearDepth = 1
        lightPass.depthAttachment.storeAction = .store
        var view = pose.view
        var parameters = SIMD4<Float>(pose.span, pose.blink.x, pose.blink.y, pose.smile)
        // Store the three affine rows. Both passes share the same skinning
        // calculation and the entire palette still fits inline in 4 KiB.
        let palette = pose.joints.map { transform in
            let rows = simd_transpose(transform)
            return simd_float3x4(rows.columns.0, rows.columns.1, rows.columns.2)
        }
        for lighting in [true, false] {
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: lighting ? lightPass : pass) else { return }
            encoder.setRenderPipelineState(lighting ? caster : pipeline)
            encoder.setDepthStencilState(depth)
            encoder.setVertexBuffer(vertices, offset: 0, index: 0)
            palette.withUnsafeBytes { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            }
            encoder.setVertexBytes(&view, length: MemoryLayout.size(ofValue: view), index: 2)
            encoder.setVertexBytes(&parameters, length: MemoryLayout.size(ofValue: parameters), index: 3)
            if !lighting {
                pose.contacts.withUnsafeBytes { bytes in
                    encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 1)
                }
                encoder.setFragmentTexture(face, index: 0)
                encoder.setFragmentTexture(shadow, index: 1)
                encoder.setFragmentBytes(&parameters, length: MemoryLayout.size(ofValue: parameters), index: 0)
            }
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint32,
                                          indexBuffer: indices, indexBufferOffset: 0)
            encoder.endEncoding()
        }
    }

    private static let shaders = """
    #include <metal_stdlib>
    using namespace metal;
    struct Input { float4 position, normal, tint; float2 secondary; };
    float3x4 skin(Input v, constant float3x4 *bones) {
        float3x4 base = bones[uint(v.position.w)];
        if (v.secondary.y == 0) return base;
        return base + (bones[uint(v.secondary.x)] - base) * v.secondary.y;
    }
    struct Output {
        float4 clip [[position]];
        float3 local, normal, tint, light;
        float strand;
        float finish [[flat]];
    };
    constant float3 sun = float3(-0.48,0.64,0.6);
    float3 fromLight(float3 p) {
        return float3(dot(p,float3(0.8,0.6,0.0))/116.0,
                      dot(p,float3(-0.36,0.48,-0.8))/116.0, 0.5-dot(p,sun)*0.0025);
    }
    vertex float4 shadowVertex(uint id [[vertex_id]], const device Input *mesh [[buffer(0)]],
                               constant float3x4 *bones [[buffer(1)]], constant float4x4 &view [[buffer(2)]]) {
        Input v = mesh[id];
        float3 point = float4(v.position.xyz,1) * skin(v,bones);
        float4 p = view * float4(point,1);
        return v.position.w == 0 ? float4(2,2,2,1) : float4(fromLight(p.xyz),1);
    }
    float visibility(depth2d<float> shadow, float3 light, float bias) {
        constexpr sampler compare(filter::linear, address::clamp_to_edge, compare_func::less_equal);
        float2 uv = 0.5 + float2(0.5,-0.5)*light.xy;
        float sum = 0;
        for (int i=0; i<8; i++) {
            float a = float(i)*2.39996;
            float2 q = float2(cos(a),sin(a))*sqrt(float(i)+0.1)*0.00186;
            sum += shadow.sample_compare(compare,uv+q,light.z-bias);
        }
        return sum * 0.125;
    }
    vertex Output poseVertex(uint id [[vertex_id]], const device Input *mesh [[buffer(0)]],
                             constant float3x4 *bones [[buffer(1)]], constant float4x4 &view [[buffer(2)]],
                             constant float4 &params [[buffer(3)]]) {
        Input v = mesh[id];
        float3x4 model = skin(v,bones);
        float4 p = view * float4(float4(v.position.xyz,1) * model, 1);
        Output o;
        o.clip = float4(2*p.xy/params.x, 0.5-p.z*0.002, 1);
        o.local = v.position.xyz;
        float3 normal = (view * float4(float4(v.normal.xyz,0) * model,0)).xyz;
        o.light = fromLight(p.xyz + normal*0.71);
        o.strand = v.tint.w;
        o.normal = normal;
        o.tint = v.tint.xyz;
        o.finish = v.normal.w;
        return o;
    }
    // Both expressions share the same forehead, cheek and jaw UVs.
    // Blink the eyes independently of the smile, including while holding a rep.
    fragment float4 shadeFigure(Output f [[stage_in]], texture2d<float> face [[texture(0)]],
                                 constant float4 &params [[buffer(0)]],
                                 constant float4 *contacts [[buffer(1)]], depth2d<float> shadow [[texture(1)]]) {
        if (f.finish == 5) {
            float opacity = 0.0;
            for (int i=0; i<3; ++i) {
                float4 center = contacts[i];
                float2 delta = (f.local.xz-center.xy)/center.z;
                opacity += center.w * pow(saturate(1.0-dot(delta,delta)),2.0);
            }
            if (opacity < 0.001) discard_fragment();
            return float4(0.17,0.10,0.075,opacity);
        }
        constexpr sampler art(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float3 n = normalize(f.normal);
        float3 p = f.local;
        int kind = int(f.finish);
        float key = dot(n,sun);
        float vis = visibility(shadow,f.light,0.0017+0.0019*(1-saturate(key)));
        float light = mix(0.92,vis,smoothstep(-0.14,0.41,key));
        float sky = saturate(0.5+0.5*n.y);
        float soft = smoothstep(-0.95,1.0,key);
        float rim = pow(1.0-saturate(abs(n.z)),2.15);
        float kick = saturate(0.66*n.y + 0.76*n.x);
        float spec = saturate(dot(n,normalize(sun+float3(0,0,1))));
        float lit = (0.48*soft+0.52*saturate(key))*(0.28+0.72*light);
        float3 fill = float3(0.547,0.473,0.442) + float3(0.16,0.192,0.225)*sky;
        float3 glow = float3(0.23,0.18,0.134)*rim*kick + float3(0.042,0.026,0.016)*rim;
        float3 color = f.tint;
        float3 diffuse = (fill + float3(0.428,0.441,0.417)*lit) * (0.855+0.145*light);
        float3 shine = float3(0.031)*light*pow(spec,10.0);
        if (kind == 1 || kind == 6) {
            float wrap = (0.60*soft+0.40*saturate(key))*(0.25+0.75*light);
            diffuse = mix(float3(0.722,0.471,0.456),float3(1.05,0.978,0.913),wrap);
            diffuse += float3(0.087,0.142,0.168)*sky;
            diffuse *= 0.927 + 0.073*light;
            shine = float3(0.055,0.047,0.04)*pow(spec,16.0)*light;
            if (kind == 1) {
                float2 px = float2(474.0 + p.x*18.2, 788.0 - p.y*18.25);
                float focus = smoothstep(0.0,3.7,abs(p.x))*(1.0-smoothstep(7.8,10.8,abs(p.x)));
                px.x -= sign(p.x)*9.55*focus*(1.0-smoothstep(2.35,4.2,abs(p.y-16.37)));
                float2 uv = px/float2(1774.0,887.0);
                float3 relaxed = face.sample(art,uv).rgb;
                float3 happy = face.sample(art,uv+float2(0.5,0)).rgb;
                float lid = p.x < 0 ? params.y : params.z;
                float eyes = smoothstep(12.8,14.25,p.y)*(1.0-smoothstep(18.8,20.2,p.y));
                float mouth = (1.0-smoothstep(9.5,10.5,p.y))*(1.0-smoothstep(5.1,7.3,abs(p.x)));
                float3 expression = mix(relaxed,happy,max(eyes*lid,mouth*params.w));
                float mask = smoothstep(4.4,8.65,p.z)*(1.0-smoothstep(10.94,12.48,abs(p.x)));
                mask *= smoothstep(0.48,2.6,p.y)*(1.0-smoothstep(29.5,31.7,p.y));
                mask *= 1.0-smoothstep(24.2,28.51,p.y+0.313*abs(p.x));
                color = mix(color,expression,mask);
                diffuse = mix(diffuse,float3(1.019,1.004,0.989),mask*(0.686+0.153*light));
                shine *= 0.38;
            }
        } else if (kind == 3) {
            // Longitudinal grain and broad satin highlights follow the swept locks.
            float s = f.strand + 0.008*sin(p.y*0.71+p.z*0.37);
            float grain = sin(s*81.0) + 0.59*sin(s*168.0) + 0.29*sin(s*239.0);
            float fibre = 1.0 + 0.062*grain/(1.0+30.0*fwidth(s));
            float gloss = pow(spec,12.0);
            color *= fibre;
            diffuse = (float3(0.397,0.331,0.327) + 0.29*sky + 0.465*lit) * (0.68+0.32*light);
            shine = float3(0.091,0.068,0.054)*(0.5+0.5*light)*(gloss+0.64*pow(spec,3.2));
            glow *= 0.84;
        } else if (kind == 4) {
            shine = float3(0.29)*(pow(spec,26.0)+0.23*pow(spec,5.0))*light;
        } else if (kind == 7 || kind == 2) {
            float grain = fract(52.982*fract(dot(f.clip.xy,float2(0.06711,0.005837))));
            diffuse *= 0.985+(grain-0.5)*0.069;
            shine = float3(0.049)*sky*pow(spec,4.0);
            glow += float3(0.08,0.071,0.065)*rim*sky;
        }
        // Contact darkening under the fringe, hem and rolled sleeves.
        float ao = 1.0;
        if (kind == 1) {
            float fringe = smoothstep(18.1,28.7,p.y - min(0.0,0.42*p.x));
            ao -= 0.175*fringe + 0.089*smoothstep(9.7,13.2,abs(p.x));
        } else if (kind == 2) {
            ao -= 0.109*smoothstep(32.1,42.4,p.y);
            ao -= 0.083*exp(-0.27*(p.y-7.4)*(p.y-7.4));
        } else if (kind == 3) {
            ao -= 0.20*(1.0-smoothstep(1.0,14.0,p.y))*smoothstep(8.0,15.0,abs(p.x));
        } else if (kind == 7 && f.tint.r<0.4) {
            ao -= 0.19*smoothstep(-4.5,3.8,p.y);
        }
        return float4(saturate((color*diffuse+shine+glow)*ao),1);
    }
    """
}
#endif
