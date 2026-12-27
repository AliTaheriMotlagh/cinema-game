// Everything with geometry: sets, props, actors, their shadows, and glass.
#include "Lighting.h"

constant bool alphaTested [[function_constant(0)]];
constant bool glassPass [[function_constant(1)]];
constant bool capturePass [[function_constant(2)]];
// Skin, hair and eyes. Everything else is drawn without the code for them, which is quicker.
constant bool bodyPass [[function_constant(3)]];
// Finished films and stills take more samples of every shadow.
constant bool carefulPass [[function_constant(4)]];

struct SurfaceVaryings {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float4 tangent;
    float2 uv;
    float4 current;
    float4 previous;
    float4 tint [[flat]];
    float shut;  // of people only: how little light gets in, as inside a mouth. See Tools/AssetPipeline/cook_mouths.py
};

struct SurfaceOutput {
    float4 direct [[color(0)]];     // a: how much of the environment the surface mirrors
    float4 ambient [[color(1)]];
    float4 normal [[color(2)]];     // xy octahedral, z roughness, w skin flag
    float2 velocity [[color(3)]];
};

vertex SurfaceVaryings surfaceVertex(
    uint id [[vertex_id]], uint instanceID [[instance_id]],
    const device StageVertex* vertices [[buffer(0)]],
    const device StageVertex* previousVertices [[buffer(1)]],
    const device InstanceUniforms* instances [[buffer(2)]],
    constant FrameUniforms& frame [[buffer(3)]]
) {
    const device StageVertex& v = vertices[id];
    const device StageVertex& old = previousVertices[id];
    const device InstanceUniforms& instance = instances[instanceID];
    float4 world = instance.model * float4(v.px, v.py, v.pz, 1.0);
    float4 before = instance.previousModel * float4(old.px, old.py, old.pz, 1.0);
    float3x3 rotation = float3x3(instance.model[0].xyz, instance.model[1].xyz, instance.model[2].xyz);
    float4 tangent = unpackDirection(v.tangent);

    SurfaceVaryings out;
    out.position = frame.viewProjection * world;
    out.world = world.xyz;
    out.normal = rotation * unpackDirection(v.normal).xyz;
    out.tangent = float4(rotation * tangent.xyz, tangent.w);
    out.uv = float2(v.u, v.v);
    out.current = frame.steadyViewProjection * world;
    out.previous = frame.previousViewProjection * before;
    out.tint = instance.tint;
    out.shut = float(v.normal >> 30) / 3.0;
    return out;
}

// Water lies in the low spots of the ground and soaks the rest.
inline float puddleMask(float2 p, float wetness) {
    float n = 0.0, amplitude = 0.55, scale = 0.35;
    for (int i = 0; i < 4; ++i) {
        float2 q = p * scale, cell = floor(q), f = fract(q);
        f = f * f * (3.0 - 2.0 * f);
        n += amplitude * mix(mix(hash12(cell), hash12(cell + float2(1, 0)), f.x),
                             mix(hash12(cell + float2(0, 1)), hash12(cell + float2(1, 1)), f.x), f.y);
        amplitude *= 0.5;
        scale *= 2.3;
    }
    return smoothstep(0.62 - 0.32 * wetness, 0.78 - 0.32 * wetness, n);
}

// Pores, creases and lips, read from the photograph of the skin: what is darker than its surroundings lies a little deeper.
inline float3 poreNormal(float3 normal, float3 world, float3 view, float2 uv, float3 texel, float mipBias, texture2d<float> photograph) {
    const float depth = 0.0009;  // metres, from the darkest pore to the skin round it
    float2 stepX = dfdx(uv), stepY = dfdy(uv);
    float3 across = dfdx(world), down = dfdy(world);
    float here = luminance(texel), around = luminance(photograph.sample(linearRepeat, uv, bias(mipBias + 3.0)).rgb) + 0.03;
    float2 rise = float2(luminance(photograph.sample(linearRepeat, uv + stepX, bias(mipBias)).rgb), luminance(photograph.sample(linearRepeat, uv + stepY, bias(mipBias)).rgb)) - here;
    rise = clamp(rise / around, -0.12, 0.12) * depth * smoothstep(0.05, 0.5, dot(normal, view));
    float3 r1 = cross(down, normal), r2 = cross(normal, across);
    float area = dot(across, r1);
    if (abs(area) < 1e-12) { return normal; }
    return normalize(abs(area) * normal - sign(area) * (rise.x * r1 + rise.y * r2));
}

fragment SurfaceOutput surfaceFragment(
    SurfaceVaryings in [[stage_in]], bool front [[front_facing]],
    constant FrameUniforms& frame [[buffer(3)]],
    constant LightUniforms* lights [[buffer(4)]],
    constant MaterialUniforms& material [[buffer(5)]],
    texture2d<float> baseMap [[texture(0)]],
    texture2d<float> normalMap [[texture(1)]],
    texture2d<float> surfaceMap [[texture(2)]],
    texture2d<float> table1 [[texture(3)]],
    texture2d<float> table2 [[texture(4)]],
    depth2d_array<float> shadows [[texture(5)]],
    texture3d<float> probeRed [[texture(6)]],
    texture3d<float> probeGreen [[texture(7)]],
    texture3d<float> probeBlue [[texture(8)]],
    texturecube<float> reflections [[texture(9)]],
    texture2d<float> mirrorMap [[texture(10)]]
) {
    if (capturePass && dot(frame.mirrorPlane, float4(in.world, 1.0)) < 0.0) { discard_fragment(); }
    float2 uv = in.uv * material.uv.xy + material.uv.zw;
    float4 base = material.baseColor;
    base.rgb *= in.tint.rgb;
    float4 texel = float4(1.0);
    if (material.maps & MAP_BASE) { texel = baseMap.sample(linearRepeat, uv, bias(frame.mipBias)); }
    base *= texel;
    if (alphaTested) {
        // Dithered edges look like fine strands once frames are blended together.
        float noise = interleavedNoise(in.position.xy, frame.frameIndex);
        if ((material.alphaCutoff > 0.0 && base.a < mix(material.alphaCutoff, noise, 0.55)) || noise < material.missing) { discard_fragment(); }
    }

    float3 smoothNormal = normalize(in.normal);
    if (!front) { smoothNormal = -smoothNormal; }
    float3 normal = smoothNormal;
    if (material.maps & MAP_NORMAL) {
        float2 xy = normalMap.sample(linearRepeat, uv, bias(frame.mipBias)).ra * 2.0 - 1.0;
        xy *= material.normalScale;
        float3 detail = float3(xy, sqrt(saturate(1.0 - dot(xy, xy))));
        float3 tangent = normalize(in.tangent.xyz - smoothNormal * dot(in.tangent.xyz, smoothNormal) + 1e-6);
        float3 bitangent = cross(smoothNormal, tangent) * in.tangent.w;
        normal = normalize(tangent * detail.x + bitangent * detail.y + smoothNormal * detail.z);
    }

    int model = bodyPass ? material.model : MATERIAL_STANDARD;
    if (!capturePass && model == MATERIAL_SKIN && (material.maps & MAP_BASE)) {
        normal = poreNormal(normal, in.world, normalize(frame.cameraPosition.xyz - in.world), uv, texel.rgb, frame.mipBias, baseMap);
    }

    if (material.model == MATERIAL_BACKING) {
        // Too far away for the lamps on the set: only the sky lights it, and its own windows after dark.
        float3 light = frame.beyond.rgb;
        for (int i = 0; i < frame.lightCount; ++i) {
            if (int(lights[i].direction.w) == LIGHT_KIND_SUN) { light += lights[i].radiance.rgb * saturate(dot(smoothNormal, -lights[i].direction.xyz)) * 0.6; }
        }
        float3 windows = surfaceMap.sample(linearRepeat, uv, bias(frame.mipBias)).rgb * material.emissive.rgb * frame.beyond.w * frame.exposure;
        float3 seen = base.rgb * light + windows;
        SurfaceOutput far;
        far.direct = capturePass ? float4(min(seen * frame.reflectionCentre.w, 30000.0), 1.0) : float4(min(seen, 30000.0), 0.0);
        far.ambient = capturePass ? float4(0.0) : float4(0.0, 0.0, 0.0, 1.0);
        far.normal = capturePass ? float4(0.0) : float4(encodeNormal(smoothNormal), 1.0, 0.0);
        far.velocity = capturePass ? float2(0.0) : (in.current.xy / in.current.w - in.previous.xy / in.previous.w) * float2(0.5, -0.5);
        return far;
    }

    float4 packed = float4(1.0);
    if (material.maps & MAP_SURFACE) { packed = surfaceMap.sample(linearRepeat, uv, bias(frame.mipBias)); }
    float occlusion = packed.r;
    float roughness = saturate(packed.g * material.roughness);
    // People keep the lie of their hair where props keep their shadows and metal. See Tools/AssetPipeline/cook_hair.py.
    float hair = 0.0, combed = 1.0;
    float3 strand = smoothNormal;
    if ((model == MATERIAL_SKIN || model == MATERIAL_HAIR) && (material.maps & MAP_SURFACE)) {
        occlusion = 1.0;
        hair = packed.b;
        if (hair > 0.01) {
            float2 lie = packed.ra * 2.0 - 1.0;
            float angle = 0.5 * atan2(lie.y, lie.x + 1e-4);
            float3 across = normalize(in.tangent.xyz - smoothNormal * dot(in.tangent.xyz, smoothNormal) + 1e-6);
            combed = saturate(length(lie));
            strand = normalize(across * cos(angle) + cross(smoothNormal, across) * in.tangent.w * sin(angle) + normal * 0.02);
            roughness = mix(roughness, 0.62, hair);
        }
    }
    float metallic = (material.maps & MAP_SURFACE) ? packed.b * material.metallic : material.metallic;
    float dielectric = 0.04 * material.specular;

    if (frame.wetness > 0.0 && material.wetResponse > 0.0 && smoothNormal.y > 0.5) {
        float wet = frame.wetness * material.wetResponse;
        float puddle = puddleMask(in.world.xz, frame.wetness) * material.wetResponse;
        base.rgb *= mix(1.0, 0.45, wet);
        roughness = mix(mix(roughness, roughness * 0.55, wet), 0.045, puddle);
        normal = normalize(mix(normal, smoothNormal, max(puddle * 0.97, wet * 0.3)));
        dielectric = mix(dielectric, 0.022, puddle);
        occlusion = mix(occlusion, 1.0, puddle);
    }

    float shut = bodyPass ? saturate(in.shut) : 0.0;
    occlusion *= 1.0 - shut * (0.55 + 0.27 * shut);

    // Widen highlights where the normal changes faster than the pixels can show.
    float3 dx = dfdx(normal), dy = dfdy(normal);
    float variance = min(0.18, 0.25 * (dot(dx, dx) + dot(dy, dy)));
    roughness = clamp(sqrt(sqrt(saturate(square(square(roughness)) + variance))), 0.045, 1.0);

    Surface s;
    s.position = in.world;
    s.normal = normal;
    s.smoothNormal = smoothNormal;
    s.view = normalize(frame.cameraPosition.xyz - in.world);
    s.model = model;
    s.scatter = frame.skinScatter;
    s.hair = bodyPass ? hair : 0.0;
    s.single = packed.g;
    s.combed = combed;
    s.strand = strand;
    if (model == MATERIAL_SKIN) { dielectric = mix(0.028, 0.018, hair); }
    if (model == MATERIAL_EYE) { roughness = 0.06; dielectric = 0.04; s.normal = normalize(mix(normal, smoothNormal, 0.8)); }
    s.roughness = roughness;
    s.albedo = base.rgb * (1.0 - metallic) * (model == MATERIAL_EYE ? 0.76 : 1.0);  // lids and lashes keep an eye darker than a sheet of paper
    s.f0 = mix(float3(dielectric), base.rgb, metallic);

    float NoV = saturate(dot(s.normal, s.view));
    SpecularFrame specular = specularFrame(s, table1, table2);
    ShadowQuery query;
    query.rotation = interleavedNoise(in.position.xy, frame.frameIndex) * 2.0 * kPi;
    float inRoom = roomShare(frame, in.world);
    query.sun = inRoom;

    float3 diffuse = 0.0, gloss = 0.0;
    // Only the lights that can reach this thing at all.
    for (uint left = material.lights; left != 0; left &= left - 1) {
        constant LightUniforms& light = lights[ctz(left)];
        LightResult r = capturePass ? evaluateLight<4, 4>(light, s, specular, shadows, table2, query)
            : carefulPass ? evaluateLight<10, 16>(light, s, specular, shadows, table2, query)
                          : evaluateLight<6, 8>(light, s, specular, shadows, table2, query);
        diffuse += r.diffuse;
        gloss += r.specular;
    }

    float3 ambientDiffuse = frame.ambient.rgb;
    float3 reflected = reflect(-s.view, s.normal);
    float3 ambientSpecular = frame.ambient.rgb;
    if (frame.flags & FRAME_HAS_PROBES) {
        ProbeSample p = sampleProbes(frame, in.world, smoothNormal, probeRed, probeGreen, probeBlue);
        ambientDiffuse += irradiance(p, model == MATERIAL_SKIN ? normalize(normal + smoothNormal) : normal) / kPi;
        ambientSpecular += radianceTowards(p, reflected, mix(0.9, 0.35, roughness));
    }
    if (!capturePass && (frame.flags & FRAME_HAS_REFLECTIONS)) {
        // Correct the captured view for where this surface stands in the room.
        float3 first = (frame.reflectionMax.xyz - in.world) / reflected;
        float3 second = (frame.reflectionMin.xyz - in.world) / reflected;
        float3 furthest = max(first, second);
        float travel = min(min(furthest.x, furthest.y), furthest.z);
        float3 direction = in.world + reflected * max(travel, 0.01) - frame.reflectionCentre.xyz;
        float mip = sqrt(roughness) * float(STAGE_REFLECTION_MIPS - 1);
        float3 room = reflections.sample(linearClamp, direction, level(mip)).rgb * frame.reflectionCentre.w;
        ambientSpecular = mix(room, ambientSpecular, smoothstep(0.55, 0.95, roughness));
        // The room was photographed for its own reflections. Out in the hall there is nothing to mirror.
        ambientSpecular = mix(frame.hallLight.rgb, ambientSpecular, inRoom);
    }
    // The glass of a mirror shows the room as it is now, people and all. Its frame stays an ordinary surface.
    float silvered = 0.0;
    if (!capturePass && material.model == MATERIAL_MIRROR && (frame.flags & FRAME_HAS_MIRROR)) {
        silvered = metallic * smoothstep(0.3, 0.1, roughness);
        float2 at = in.current.xy / in.current.w * float2(0.5, -0.5) + 0.5;
        gloss *= 1.0 - silvered;  // the lamps are in the reflection already
        ambientSpecular = mix(ambientSpecular, mirrorMap.sample(linearClamp, at + (normal.xy - smoothNormal.xy) * 0.02, level(0)).rgb, silvered);
    }

    float3 response = environmentResponse(s.f0, roughness, NoV);
    float horizon = saturate(1.0 + dot(reflected, smoothNormal));
    float specularOcclusion = saturate(pow(NoV + occlusion, exp2(-16.0 * roughness - 1.0)) - 1.0 + occlusion) * horizon * horizon;

    float3 direct = (diffuse * s.albedo + gloss) * (1.0 - 0.6 * shut);
    // What light there is inside of a mouth has been on flesh before.
    float3 ambient = ambientDiffuse * s.albedo * occlusion * mix(float3(1.0), float3(1.0, 0.66, 0.58), shut);
    float3 mirrored = ambientSpecular * response * specularOcclusion;
    if (material.model == MATERIAL_FABRIC) {
        // Loose fibres catch light at grazing angles.
        ambient += ambientDiffuse * s.albedo * pow(1.0 - NoV, 3.0) * 0.6;
        direct += diffuse * s.albedo * pow(1.0 - NoV, 4.0) * 0.5;
    }
    float3 glow = material.emissive.rgb * in.tint.w * frame.exposure;
    // Paper and glass are thicker towards the edge, seen from the side, so a lit globe looks round.
    if (material.model == MATERIAL_EMISSIVE) { glow *= ((material.maps & MAP_BASE) ? base.rgb : in.tint.rgb) * mix(0.6, 1.08, sqrt(NoV)); }
    direct += glow;

    SurfaceOutput out;
    if (glassPass) {
        float cover = saturate(luminance(response) + base.a * (1.0 - luminance(response)));
        out.direct = float4(direct * base.a + gloss * (1.0 - base.a) + mirrored + ambient * base.a, cover);
        out.ambient = 0.0;
        out.normal = 0.0;
        out.velocity = 0.0;
        return out;
    }
    if (capturePass) {
        out.direct = float4(min((direct + ambient + ambientDiffuse * s.f0) * frame.reflectionCentre.w, 30000.0), 1.0);
        out.ambient = 0.0;
        out.normal = 0.0;
        out.velocity = 0.0;
        return out;
    }
    out.direct = float4(min(direct, 30000.0), luminance(response) * specularOcclusion * (1.0 - silvered));
    out.ambient = float4(min(ambient + mirrored, 30000.0), 1.0);
    out.normal = float4(encodeNormal(s.normal), roughness, model == MATERIAL_SKIN ? 1.0 - hair : 0.0);
    float2 now = in.current.xy / in.current.w, then = in.previous.xy / in.previous.w;
    out.velocity = (now - then) * float2(0.5, -0.5);
    return out;
}

struct ShadowVaryings {
    float4 position [[position]];
    float2 uv;
};

vertex ShadowVaryings shadowVertex(
    uint id [[vertex_id]], uint instanceID [[instance_id]],
    const device StageVertex* vertices [[buffer(0)]],
    const device InstanceUniforms* instances [[buffer(2)]],
    constant float4x4& lightMatrix [[buffer(3)]]
) {
    const device StageVertex& v = vertices[id];
    ShadowVaryings out;
    out.position = lightMatrix * (instances[instanceID].model * float4(v.px, v.py, v.pz, 1.0));
    out.uv = float2(v.u, v.v);
    return out;
}

fragment void shadowFragment(
    ShadowVaryings in [[stage_in]], constant MaterialUniforms& material [[buffer(5)]], texture2d<float> baseMap [[texture(0)]]
) {
    float2 uv = in.uv * material.uv.xy + material.uv.zw;
    if (baseMap.sample(linearRepeat, uv).a * material.baseColor.a < material.alphaCutoff) { discard_fragment(); }
}
