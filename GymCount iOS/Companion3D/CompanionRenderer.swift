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
    private let artwork: [MTLTexture]
    private let shadow: MTLTexture

    enum Failure: Error { case allocation }

    let character: CompanionCharacter

    init(device: MTLDevice, artwork: Data, character: CompanionCharacter) throws {
        self.character = character
        self.device = device
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        self.samples = samples
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true]
        let mesh = try CompanionMesh(character: character, artwork: artwork)
        self.artwork = try mesh.textures.map { try loader.newTexture(data: $0, options: options) }
        let options3D = MTLCompileOptions()
        options3D.preprocessorMacros = ["NAVIGATOR": NSNumber(value: character == .xinglan ? 1 : 0)]
        let lib = try device.makeLibrary(source: Self.shaders, options: options3D)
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
        var performance = pose.features
        var support = pose.clothSupport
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
            encoder.setVertexBytes(&performance, length: MemoryLayout.size(ofValue: performance), index: 4)
            encoder.setVertexBytes(&support, length: MemoryLayout.size(ofValue: support), index: 5)
            if !lighting {
                encoder.setFragmentBytes(&performance, length: MemoryLayout.size(ofValue: performance), index: 2)
                pose.contacts.withUnsafeBytes { bytes in
                    encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 1)
                }
                encoder.setFragmentTexture(artwork[0], index: 0)
                if character == .xinglan {
                    encoder.setFragmentTexture(artwork[1], index: 2)
                    encoder.setFragmentTexture(artwork[2], index: 3)
                    let facing = view * pose.joints[CompanionBone.head.rawValue]
                    var sun = simd_transpose(facing) * SIMD4<Float>(-0.48,0.64,0.60,0)
                    encoder.setFragmentBytes(&sun, length: MemoryLayout.size(ofValue: sun), index: 3)
                }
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
    struct Input { float4 position, normal, tint; float2 secondary, uv; };
    float3x4 skin(Input v, constant float3x4 *bones) {
        float3x4 base = bones[uint(v.position.w)];
        if (v.secondary.y == 0) return base;
        return base + (bones[uint(v.secondary.x)] - base) * v.secondary.y;
    }
    struct Output {
        float4 clip [[position]];
        float3 local, normal, tint, light;
        float2 uv;
        float strand;
        float finish [[flat]];
    };
    constant float3 sun = float3(-0.48,0.64,0.6);
    float3 fromLight(float3 p) {
        return float3(dot(p,float3(0.8,0.6,0.0))/116.0,
                      dot(p,float3(-0.36,0.48,-0.8))/116.0, 0.5-dot(p,sun)*0.0025);
    }
    // Blend shapes in head space. The lids follow the cornea, the cheek
    // pushes up and the mandible moves down and back around the jaw hinge.
    float3 sculpt(Input v, float4 params, float4 face) {
        float3 p = v.position.xyz;
        #if NAVIGATOR
        float blink = p.x < 0 ? params.y : params.z;
        if (v.normal.w == 13 || v.normal.w == 14) return p + blink*v.tint.xyz;
        if (v.normal.w == 10 && p.z>1.0) {
            float jaw = 1.-smoothstep(1.,7.,p.y);
            float brow = (1.-smoothstep(.6,2.1,abs(p.y-14.6)))*v.tint.w;
            p.y += .47*brow*face.z - jaw*.56*face.w;
            p.z -= .26*jaw*face.w;
        }
        return p;
        #else
        if (v.normal.w != 1 || p.z < 2.5) return p;
        float front = smoothstep(2.5,10.0,p.z);
        float side = abs(p.x);
        float mouth = 1.0-smoothstep(3.7,8.1,side);
        float jaw = (1.0-smoothstep(5.4,8.0,p.y)) * front;
        float lips = mouth*(1.0-smoothstep(1.2,3.1,abs(p.y-6.65)))*front;
        float cheek = (1.0-smoothstep(1.4,5.2,length(float2(side-7.1,p.y-11))))*front;
        float lift = params.w;
        float lid = p.x<0 ? params.y : params.z;
        float eye = (1.0-smoothstep(1.8,4.2,abs(p.y-16.4))) * smoothstep(0.7,4.7,side) * front;
        float brow = (1.0-smoothstep(1.7,4.3,abs(p.y-22.6))) * front;
        float open = face.w;
        p.x += lips*p.x*(0.115*lift-0.09);
        p.y += -0.67*open*jaw + lips*(lift-0.57)*0.75;
        p.y += (1.0-open)*mouth*jaw*0.35;
        p.y += cheek*0.55*lift + brow*(0.88*face.z - 0.25*lid);
        p.z += 0.39*cheek*lift - 0.46*jaw*open - 0.27*eye*lid;
        return p;
        #endif
    }
    float3 drape(float3 point, float material, float support) {
        #if NAVIGATOR
        if (material == 19 && point.y < support + 1.5) {
            float drop = max(0.,support+1.5-point.y);
            point.x += sign(point.x)*drop*.24;
            point.z -= drop*.71;
            point.y = support+1.5/(1+drop*.68);
        }
        #endif
        return point;
    }
    vertex float4 shadowVertex(uint id [[vertex_id]], const device Input *mesh [[buffer(0)]],
                               constant float3x4 *bones [[buffer(1)]], constant float4x4 &view [[buffer(2)]],
                               constant float4 &params [[buffer(3)]], constant float4 &performance [[buffer(4)]],
                               constant float &support [[buffer(5)]]) {
        Input v = mesh[id];
        float3 point = float4(sculpt(v,params,performance),1) * skin(v,bones);
        float4 p = view * float4(drape(point,v.normal.w,support),1);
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
                             constant float4 &params [[buffer(3)]], constant float4 &performance [[buffer(4)]],
                               constant float &support [[buffer(5)]]) {
        Input v = mesh[id];
        float3x4 model = skin(v,bones);
        float3 point = float4(sculpt(v,params,performance),1) * model;
        float4 p = view * float4(drape(point,v.normal.w,support),1);
        Output o;
        o.clip = float4(2*p.xy/params.x, 0.5-p.z*0.002, 1);
        o.local = v.position.xyz;
        float3 normal = (view * float4(float4(v.normal.xyz,0) * model,0)).xyz;
        o.light = fromLight(p.xyz + normal*0.71);
        o.uv = v.uv;
        o.strand = v.tint.w;
        o.normal = normal;
        o.tint = v.tint.xyz;
        o.finish = v.normal.w;
        return o;
    }
    // A rounded aperture sits over the eyeball. The top lash travels
    // down to meet the lower lid, without fading a second eye over it.
    float3 eyeColor(float2 pixel, float2 gaze, float lid, float3 skin, float3 base, float aa) {
        float side = pixel.x<474 ? -1.0 : 1.0;
        float x = abs(pixel.x-474.0), y = pixel.y;
        float v = (x-125.0)/59.0;
        float arc = sqrt(saturate(1.0-v*v));
        float top = 493.0 - 45.0*arc - 10.0*v;
        float bottom = 493.0 + 27.0*arc - 10.0*v;
        float closed = 501.0 - 21.0*arc - 6.0*v;
        float upper = mix(top-12.0*min(0.0,gaze.y),closed,lid);
        float lower = mix(bottom,closed,lid);
        float2 delta = float2(x-117.5-side*19.0*gaze.x, y-486.0+13.5*gaze.y);
        // Round, warm irises with a shaded rim, a pupil and a catchlight
        // which moves less than the eye. The upper lid casts a soft shadow.
        float radius = length(delta);
        float3 iris = mix(float3(0.20,0.093,0.048),float3(0.56,0.298,0.116),smoothstep(-23.0,33.0,delta.y));
        iris *= 1.0-0.49*smoothstep(31.0,39.0,radius);
        iris = mix(float3(0.095,0.045,0.027),iris,smoothstep(22.0-aa,22.0+aa,radius));
        float sclera = smoothstep(0.0,19.0,min(y-upper,lower-y));
        float3 eye = mix(iris,float3(1.0,0.924,0.844)*(0.79+0.21*sclera),smoothstep(39.0-aa,39.0+aa,radius));
        eye *= 0.73+0.27*smoothstep(0.0,19.0,y-upper);
        float shine = 1.0-smoothstep(5.8-aa,5.8+aa,length(delta+float2(side*10.0,14.0)));
        shine += 0.64*(1.0-smoothstep(2.7-aa,2.7+aa,length(delta-float2(side*9.0,12.0))));
        eye += (1.0-eye)*saturate(shine);
        float edge = min(59.0-abs(x-125.0),min(y-upper,lower-y));
        float opening = smoothstep(-aa,aa,edge) * (1.0-smoothstep(0.83,1.0,lid));
        float3 line = float3(0.193,0.086,0.052);
        float3 result = mix(skin,eye,opening);
        // A tapered sweep, including the upturned outer corner.
        float d = clamp(v,-1.0,0.84);
        float arch = sqrt(1.0-d*d);
        float eyelash = mix(493.0-45.0*arch-10.0*d-12.0*min(0.0,gaze.y),501.0-21.0*arch-6.0*d,lid);
        float tip = max(0.0,v-0.84);
        eyelash += tip*(55.0-126.0*tip);
        float weight = smoothstep(-1.04,-0.23,v)*(1.0-smoothstep(0.89,1.36,v));
        float thickness = (5.3+2.6*d)*weight;
        float lash = thickness-abs(y-eyelash+0.66*thickness);
        // Fine outer lashes lift with the same eyelid.
        float outside = saturate((v-0.14)*1.25);
        float hairs = sin(v*36.0+0.36*(y-eyelash));
        float flick = smoothstep(0.63,0.99,hairs)*outside*(1.0-smoothstep(0.84,1.1,v));
        float ink = smoothstep(-aa,aa,lash+flick*8.0)*smoothstep(0.0,0.23,weight);
        float shadow = 1.0-smoothstep(1.0,24.0,-lash);
        result *= 1.0 - float3(0.28,0.41,0.48)*shadow*weight;
        result = mix(result,line,ink);
        float bounds = smoothstep(51.0,65.0,x)*(1.0-smoothstep(201.0,213.0,x));
        bounds *= smoothstep(410.0,435.0,y)*(1.0-smoothstep(520.0,534.0,y));
        return mix(base,result,bounds);
    }
    #if NAVIGATOR
    // The eyes, brows and lips come from the portrait UVs. Keep the sclera
    // fixed as the two irises follow the gaze target. The lids are meshes.
    float3 portraitColor(texture2d<float> face, float2 uv, float mask, float4 motion, float smile) {
        constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float2 pixel = uv * 1254.0;
        float2 p = pixel - float2(658,0);
        float eye = abs(p.x)-141;
        float iris = (1-smoothstep(36.,70.,abs(eye))) * (1-smoothstep(22.,42.,abs(p.y-661)));
        pixel -= iris*motion.xy*float2(23,-15);
        float x = p.x / (61 + 6*smile);
        float lip = saturate(1-x*x);
        float gap = 14.0 * smoothstep(.12,.91,motion.w);
        float mid = 868.0 - (9.0+4*smile)*x*x + gap*.45;
        float y = pixel.y-mid;
        float opening = lip*gap;
        float blend = 1-smoothstep(17.,53.,abs(y));
        pixel.y -= blend*lip*(gap*.48 + clamp(y,-opening,opening));
        float3 color = face.sample(s,pixel/1254.0).rgb;
        if (abs(x)<1.0 && gap>0.5) {
            float aa = clamp(fwidth(pixel.y)*.36,1.,5.);
            float cover = (1-smoothstep(opening-aa,opening+aa,abs(y))) * smoothstep(0.,2.,opening);
            float3 inside = mix(float3(.39,.105,.176),float3(.98,.47,.51),smoothstep(-1.,9.,y));
            inside = mix(inside,float3(1.,.956,.89),1.-smoothstep(3.,5.,y+opening));
            color = mix(color,inside,cover);
        }
        return mix(float3(1,.824,.776),color,mask);
    }
    #endif

    fragment float4 shadeFigure(Output f [[stage_in]], texture2d<float> face [[texture(0)]],
                                 #if NAVIGATOR
                                 texture2d<float> uniformArt [[texture(2)]], texture2d<float> panelArt [[texture(3)]],
                                 constant float4 &headLight [[buffer(3)]],
                                 #endif
                                 constant float4 &params [[buffer(0)]],
                                 constant float4 *contacts [[buffer(1)]], constant float4 &performance [[buffer(2)]], depth2d<float> shadow [[texture(1)]]) {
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
        #if NAVIGATOR
        float edge = smoothstep(.73,.99,rim);
        float band = smoothstep(.15,.24,key);
        if (kind >= 10) {
            float alpha = 1;
            if (kind == 10) {
                color = portraitColor(face,f.uv,f.strand,performance,params.w);
                // A jaw/temple mask in head space keeps shadows off the eyes.
                float farSide = -p.x * headLight.x;
                float boundary = 8.4 + 3.2*headLight.z - .014*(p.y-13)*(p.y-13);
                band = 1.-smoothstep(boundary-.7,boundary+.6,farSide);
            } else if (kind == 14) {
                color = float3(.214,.116,.158);
            } else if (kind == 15) {
                color = uniformArt.sample(art,f.uv).rgb;
            } else if (kind == 18 || kind == 19) {
                color = panelArt.sample(art,f.uv).rgb;
            } else if (kind != 17 && kind != 16) {
                color = face.sample(art,f.uv).rgb;
                if (kind == 13) {
                    // The lower lid rolls upward with its back face visible.
                    // Shade both lids as part of the cheek to avoid a dark strip.
                    band = 1.;
                    edge = 0.;
                    alpha = f.strand*smoothstep(.068,.29,p.x<0 ? params.y : params.z);
                    if (alpha<.008) discard_fragment();
                }
            }
            bool skin = kind == 10 || kind == 13;
            float3 low = skin ? float3(.99,.82,.83) : float3(.828,.817,.94);
            float shadowTone = skin ? 1.0 : .94+.06*vis;
            float3 ink = skin ? float3(.57,.23,.22) : float3(.18,.115,.31);
            if (kind == 19) {
                float trim = smoothstep(.963,.989,f.strand);
                color = mix(color,float3(1,.82,.56),trim);
            }
            if (kind == 16) {
                low = float3(.65,.43,.29);
                color += smoothstep(.64,.79,spec)*float3(.14,.28,.37);
            }
            float3 litColor = color * mix(low,float3(1),band) * shadowTone;
            if (kind == 12) litColor += .047*rim*kick;
            return float4(mix(litColor,ink,edge*.52),alpha);
        }
        // Shared skeleton, hands, lower body, watch and exercise equipment.
        float3 tint = mix(float3(.64,.59,.78),float3(1),smoothstep(.13,.21,lit));
        if (kind == 6) tint = mix(float3(.95,.69,.71),float3(1),smoothstep(-.06,.23,key)*(.74+.26*vis));
        float3 enamel = kind == 4 ? float3(.19,.17,.13)*smoothstep(.71,.79,spec) : float3(0);
        if (kind == 4) tint = mix(float3(.69,.48,.34),float3(1),smoothstep(-.3,.53,key));
        if (kind == 7) tint *= .8+.20*vis;
        float contour = kind == 6 ? smoothstep(.55,.92,rim) : edge;
        float3 ink = kind == 6 ? float3(.64,.27,.24) : float3(.18,.11,.29);
        return float4(mix(color*tint+enamel+rim*kick*.06,ink,contour*.59),1);
        #else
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
                float2 size = float2(1774.0,887.0);
                float2 uv = px/size;
                float3 expression = face.sample(art,uv).rgb;
                float aa = clamp(0.55*fwidth(px.y),1.1,8.0);
                if (p.y>13.6 && p.y<21.1 && abs(p.x)>2.5) {
                    float lid = p.x < 0 ? params.y : params.z;
                    float2 skinUV = float2(px.x+887.0,427.0+0.27*(px.y-427.0))/size;
                    float3 skin = face.sample(art,skinUV).rgb;
                    float3 lower = face.sample(art,float2(uv.x,533.0/887.0)).rgb;
                    skin = mix(skin,lower,smoothstep(479.0,529.0,px.y));
                    expression = eyeColor(px,performance.xy,lid,skin,expression,aa);
                }
                float mouth = (1.0-smoothstep(9.5,10.5,p.y))*(1.0-smoothstep(5.1,7.3,abs(p.x)));
                if (mouth > 0) {
                    float3 laugh = face.sample(art, uv+float2(0.5,0)).rgb;
                    expression = mix(expression,laugh,mouth*smoothstep(0.2,0.76,performance.w));
                }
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
        #endif
    }
    """
}
