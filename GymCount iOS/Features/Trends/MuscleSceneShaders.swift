enum MuscleSceneShaders {
    // A muted reference layer keeps the selected deep structure visible
    // without stacking transparent surfaces over the bones.
    static let referenceShader = """
    #pragma opaque
    #pragma body
    float3 n = normalize(float3(_surface.normal));
    float front = saturate(dot(n, normalize(float3(_surface.view))));
    float key = saturate(dot(n, normalize(float3(-0.35, 0.76, 0.6))));
    float shade = 0.53 + 0.26 * front + 0.28 * key;
    _output.color = float4(float3(_surface.diffuse.rgb) * shade, 1);
    """

    // Mesh channels hold chart coverage, local occlusion and clearance
    // from the muscle border. They travel with the skin through a full orbit.
    static let castGeometry = """
    #pragma varyings
    float3 sculpture;
    #pragma body
    out.sculpture = float3(_geometry.color.rgb);
    _geometry.color = float4(1);
    """

    static let castShader = """
    #pragma arguments
    float cloth;
    float rimIntensity;
    float heat;
    float focus;
    #pragma opaque
    #pragma body
    float3 N = normalize(float3(_surface.normal));
    float3 V = normalize(float3(_surface.view));
    float3 tint = float3(_surface.diffuse.rgb);
    float3 atlas = float3(_surface.multiply.rgb);
    float3 eye = (scn_node.inverseModelViewTransform * float4(V, 0)).xyz;
    // Preserve fiber detail around the flanks. The sculpted face has zero chart weight.
    float turn = mix(0.30, 1.0, cloth) * smoothstep(0.50, 0.98, abs(eye.x));
    float weight = in.sculpture.x * (1.0 - turn);
    float occlusion = exp(-2.8 * in.sculpture.y);
    float3 L = normalize(float3(-0.49, 0.70, 0.55));
    float key = dot(N, L);
    float facing = saturate(dot(N, V));
    float bounce = saturate(dot(N, normalize(float3(0.77, 0.18, -0.42))));
    float spec = pow(saturate(dot(N, normalize(V + L))), 19.0);
    float diffuse = 0.053 + 0.51 * saturate(0.24 + 0.76 * key) + 0.115 * bounce + 0.112 * spec;
    float valley = 0.70 + 0.30 * smoothstep(0.0, 0.75, in.sculpture.z);
    float3 body = float3(0.99, 0.98, 1.0) * diffuse * occlusion * valley * mix(1.0, 0.135, cloth);
    float3 lit = tint * mix(body, atlas * (0.84 + 0.13 * key) + mix(0.065, 0.007, cloth), weight);
    lit *= 1.0 + heat * (0.60 + 2.1 * cloth);
    // Keep edge light out of occluded creases such as eyelids and nostrils.
    float rim = pow(1.0-facing,3.8) * (0.26 + 0.74 * smoothstep(-0.15, 0.9, N.y));
    lit += float3(0.75,0.69,0.64) * rim * rimIntensity * occlusion * occlusion * mix(1.0, 0.28, cloth);
    if (focus > 0.0) {
        // A warm, luminous inner stroke stays inside the selected triangles.
        float dist = in.sculpture.z;
        float feather = clamp(fwidth(dist), 0.014, 0.13);
        float border = 1.0 - smoothstep(0.14 - feather, 0.14 + feather, dist);
        float shade = mix(diffuse * occlusion, dot(atlas, float3(0.3,0.6,0.1)), weight * (1.0 - cloth));
        lit = float3(1.0, 0.43, 0.035) * (0.35 + 1.75 * shade) + 0.12 * spec;
        lit = mix(lit, float3(1.0, 0.87, 0.43), border);
    } else if (focus < 0.0) {
        lit = 0.72 * mix(lit, float3(dot(lit, float3(0.21,0.72,0.07))), 0.68);
    }
    _output.color = float4(lit, 1);
    """

}
