// Film lights: every fixture is a glowing rectangle with a real size, so softness, reflections and
// falloff all come from the same geometry. Polygon integration follows Heitz et al., "Real-Time
// Polygonal-Light Shading with Linearly Transformed Cosines", 2016 (see THIRD_PARTY.md).
#ifndef Lighting_h
#define Lighting_h

#include "Common.h"

constexpr sampler shadowCompare(filter::linear, address::clamp_to_edge, compare_func::less_equal);

struct ShadowQuery {
    float rotation;
    float sun;          // how much of the sun gets here at all
};

// A set inside a studio: 1 in the room, 0 in the dark hall round it. Light falls out where a wall has rolled away, towards +Z.
inline float roomShare(constant FrameUniforms& frame, float3 p) {
    if (frame.roomLow.w <= 0.0) { return 1.0; }
    float3 over = max(frame.roomLow.xyz - p, p - frame.roomHigh.xyz);
    float side = max(max(over.x, over.y), frame.roomLow.z - p.z) * 9.0;
    float front = (p.z - frame.roomHigh.z) * 0.5;
    return 1.0 - smoothstep(0.0, 1.0, max(side, front));
}

// Share of the light that reaches a point, 0...1. The penumbra widens with the size of the fixture and the
// distance from the object that casts the shadow, as it does on set. First it looks for what stands in the way, then it asks
// how much of the light gets past. How often it does either is known when the shader is compiled: that makes the loops
// twice as fast, and shadows are most of the work of a picture.
template <int looks, int taps>
inline float shadowVisibility(
    constant LightUniforms& light, float3 position, float3 normal, depth2d_array<float> shadows, float rotation
) {
    int slice = int(light.shadow.x);
    if (slice < 0) { return 1.0; }

    bool sun = light.direction.w == LIGHT_KIND_SUN;
    float3 toLight = sun ? -light.direction.xyz : normalize(light.position.xyz - position);
    float slope = 1.0 - saturate(dot(normal, toLight));
    float reach = sun ? 4.0 : distance(light.position.xyz, position);
    float3 p = position + normal * (0.0035 + 0.0035 * slope) * max(1.0, reach * 0.5) + toLight * 0.004;

    float4 clip = light.shadowMatrix * float4(p, 1.0);
    if (clip.w <= 0.0) { return 1.0; }
    float3 ndc = clip.xyz / clip.w;
    if (any(abs(ndc.xy) > 1.0) || ndc.z > 1.0) { return 1.0; }
    float2 uv = float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);

    float nearPlane = light.shadow.y, farPlane = light.shadow.z;
    float texel = 1.0 / float(shadows.get_width());
    float2 halfSize = float2(light.right.w, light.up.w) * light.shadow.w;
    // Depths in the map times this are metres for the sun, and the other way up, one over metres, for a lamp. That is just
    // what the width of a penumbra is worked out from.
    float unit = (farPlane - nearPlane) / (sun ? 1.0 : farPlane * nearPlane);

    // Offset, in texture space, at which a ray to the edge of the source crosses the plane of the nearest blocker there can be.
    float gap = sun ? min(ndc.z * unit, 6.0) : min(2.3333 * (1.0 / nearPlane - ndc.z * unit), ndc.z * unit);
    float2 search = clamp(halfSize * gap * 0.5, texel * 1.5, 0.12);

    float blockerSum = 0.0, blockers = 0.0, lean = max(search.x, search.y) * 0.004;
    float2 way = float2(cos(rotation), sin(rotation));
    for (int i = 0; i < looks; ++i) {
        float far = sqrt((float(i) + 0.5) / float(looks));
        float d = shadows.sample(nearestClamp, uv + way * far * search, slice, level(0));
        way = goldenTurn * way;
        if (d < ndc.z - 0.0005 - far * lean) {
            blockerSum += d;
            blockers += 1.0;
        }
    }
    if (blockers == 0.0) { return 1.0; }
    // Whatever way the light could come, something stands in it.
    if (blockers == float(looks)) { return 0.0; }
    float2 radius = clamp(halfSize * max(ndc.z - blockerSum / blockers, 0.0) * unit * 0.5, texel * 0.9, 0.12);

    float lit = 0.0;
    lean = max(radius.x, radius.y) * 0.004;
    way = float2(cos(rotation + 1.7), sin(rotation + 1.7));
    for (int i = 0; i < taps; ++i) {
        float far = sqrt((float(i) + 0.5) / float(taps));
        lit += shadows.sample_compare(shadowCompare, uv + way * far * radius, slice, ndc.z - far * lean, level(0));
        way = goldenTurn * way;
    }
    return lit / float(taps);
}

inline float shadowHard(constant LightUniforms& light, float3 position, depth2d_array<float> shadows) {
    int slice = int(light.shadow.x);
    if (slice < 0) { return 1.0; }
    float4 clip = light.shadowMatrix * float4(position, 1.0);
    if (clip.w <= 0.0) { return 1.0; }
    float3 ndc = clip.xyz / clip.w;
    if (any(abs(ndc.xy) > 1.0) || ndc.z > 1.0) { return 1.0; }
    float2 uv = float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
    return shadows.sample_compare(shadowCompare, uv, slice, ndc.z - 0.0008, level(0));
}

// How bright the fixture looks from a direction: barn doors, grids and lenses all shape this.
inline float beamShape(constant LightUniforms& light, float3 fromLight) {
    if (light.direction.w == LIGHT_KIND_OMNI) { return 1.0; }
    float c = dot(fromLight, light.direction.xyz);
    float edge = saturate((c - light.beam.y) / max(light.beam.x - light.beam.y, 1e-4));
    // A grid lets through what comes straight ahead.
    return edge * edge * (3.0 - 2.0 * edge) * (light.beam.w > 0.0 ? square(saturate(c)) : 1.0);
}

inline float rangeFade(float distanceSquared, float range) {
    float x = distanceSquared / (range * range);
    return square(saturate(1.0 - x * x));
}

inline float3 edgeVector(float3 a, float3 b) {
    float x = dot(a, b), y = abs(x);
    float n = 0.8543985 + (0.4965155 + 0.0145206 * y) * y;
    float d = 3.4175940 + (4.1616724 + y) * y;
    float v = n / d;
    float theta = x > 0.0 ? v : 0.5 * rsqrt(max(1.0 - x * x, 1e-7)) - v;
    return cross(a, b) * theta;
}

struct LightQuad {
    float3 corner[4];
};

inline LightQuad quadOf(constant LightUniforms& light, float3 position) {
    float3 centre = light.position.xyz - position;
    float3 x, y;
    if (light.direction.w == LIGHT_KIND_OMNI) {
        // A round lamp looks like a disc of the same width from everywhere.
        float3 forward = normalize(-centre);
        float3 side = normalize(cross(abs(forward.y) < 0.95 ? float3(0, 1, 0) : float3(1, 0, 0), forward));
        x = side * light.right.w;
        y = cross(forward, side) * light.up.w;
    } else {
        x = light.right.xyz * light.right.w;
        y = light.up.xyz * light.up.w;
    }
    LightQuad q;
    q.corner[0] = centre - x - y;
    q.corner[1] = centre + x - y;
    q.corner[2] = centre + x + y;
    q.corner[3] = centre - x + y;
    return q;
}

// Vector form factor of the rectangle: direction is where the light comes from, length is how much of the
// hemisphere it fills (1 is all of it).
inline float3 formFactor(LightQuad q, float3x3 transform) {
    float3 a = normalize(transform * q.corner[0]);
    float3 b = normalize(transform * q.corner[1]);
    float3 c = normalize(transform * q.corner[2]);
    float3 d = normalize(transform * q.corner[3]);
    return edgeVector(a, b) + edgeVector(b, c) + edgeVector(c, d) + edgeVector(d, a);
}

inline float horizonClip(float cosine, float size, texture2d<float> table) {
    float2 uv = float2(cosine * 0.5 + 0.5, size) * (63.0 / 64.0) + 0.5 / 64.0;
    return table.sample(linearClamp, uv, level(0)).w;
}

struct Surface {
    float3 position;
    float3 normal;       // with detail
    float3 smoothNormal; // without
    float3 view;
    float3 albedo;       // diffuse reflectance
    float3 f0;
    float roughness;
    int model;
    float scatter;
    float hair;          // how much of this is hair, painted or cut out
    float single;        // one strand against the next, 0.5 in the middle
    float combed;        // how much its strands lie the same way
    float3 strand;       // the way the hair lies
};

struct SpecularFrame {
    float3x3 transform;
    float3 scale;
    float determinant;
    float stretch;       // how much longer it can make an edge, squared
};

inline SpecularFrame specularFrame(thread const Surface& s, texture2d<float> table1, texture2d<float> table2) {
    float NoV = saturate(dot(s.normal, s.view));
    float2 uv = float2(s.roughness, sqrt(1.0 - NoV)) * (63.0 / 64.0) + 0.5 / 64.0;
    float4 t1 = table1.sample(linearClamp, uv, level(0));
    float4 t2 = table2.sample(linearClamp, uv, level(0));
    float3 tangent = normalize(s.view - s.normal * dot(s.view, s.normal) + float3(1e-5, 0.0, 0.0));
    float3 bitangent = cross(s.normal, tangent);
    float3x3 inverseM = float3x3(float3(t1.x, 0, t1.y), float3(0, 1, 0), float3(t1.z, 0, t1.w));
    SpecularFrame f;
    f.transform = inverseM * transpose(float3x3(tangent, bitangent, s.normal));
    f.scale = s.f0 * t2.x + (1.0 - s.f0) * t2.y;
    f.determinant = abs(t1.x * t1.w - t1.y * t1.z);
    f.stretch = max(1.0, max(t1.x * t1.x + t1.y * t1.y, t1.z * t1.z + t1.w * t1.w));
    return f;
}

// Skin lets light bleed round the terminator, red furthest. `size` is the share of the hemisphere the source fills;
// pass 0 for a source so distant that only its direction matters, and the result is per unit of light.
inline float3 diffuseResponse(thread const Surface& s, float3 direction, float size, texture2d<float> table2) {
    float cosine = dot(s.normal, direction);
    float amount = size > 0.0 ? size : 1.0;
    float plain = size > 0.0 ? horizonClip(cosine, size, table2) * size : saturate(cosine);
    if (s.model != MATERIAL_SKIN && s.model != MATERIAL_HAIR) { return float3(plain); }
    float smoothCosine = dot(s.smoothNormal, direction);
    float3 wrap = mix(float3(0.095, 0.055, 0.045), float3(0.12), s.hair) * s.scatter;
    float3 mixed = mix(float3(cosine), float3(smoothCosine), float3(0.36, 0.25, 0.21) * s.scatter);
    float3 wrapped = saturate((mixed + wrap) / square(1.0 + wrap));
    return mix(float3(plain), wrapped * amount, saturate(1.0 - size));
}

// Light on strands of hair, after Marschner's three paths in the short form of Brian Karis (Epic Games, SIGGRAPH 2016):
// off the outside, through the strand, and back out after a bounce inside, which takes on the colour of the hair.
// `spread` is how wide the source is. The result is per unit of illuminance.
inline float schlick(float f0, float cosine) { return f0 + (1.0 - f0) * pow(1.0 - saturate(cosine), 5.0); }

inline float3 strandResponse(thread const Surface& s, float3 L, float spread) {
    float sinL = clamp(dot(s.strand, L), -1.0, 1.0), sinV = clamp(dot(s.strand, s.view), -1.0, 1.0);
    float cosD = max(cos(0.5 * abs(asin(sinV) - asin(sinL))), 0.1);
    float3 aroundL = L - sinL * s.strand, aroundV = s.view - sinV * s.strand;
    float cosPhi = dot(aroundL, aroundV) * rsqrt(dot(aroundL, aroundL) * dot(aroundV, aroundV) + 1e-4);
    float middle = sqrt(saturate(0.5 + 0.5 * cosPhi));
    float shift = 0.035 + (s.single - 0.5) * 0.08;
    float3 width = sqrt(square(float3(0.26, 0.17, 0.38) + (1.0 - s.combed) * 0.35) + square(spread));
    float3 along = exp(-0.5 * square((sinL + sinV - float3(-2.0 * shift, shift, 4.0 * shift)) / width)) / (2.5066 * width);
    float3 body = clamp(s.albedo, 0.004, 0.95);

    // A head of hair shades itself: light from behind gets less far than on a single strand.
    float behind = saturate(-dot(s.view, L));
    float3 outside = float3(along.x * 0.25 * middle * schlick(0.046, sqrt(saturate(0.5 + 0.5 * dot(s.view, L)))) * mix(0.8, 0.14, behind));
    float bounce = schlick(0.046, cosD * 0.5);
    float3 inside = along.z * exp(17.0 * cosPhi - 16.78) * square(1.0 - bounce) * bounce * pow(body, 0.8 / cosD);
    float bend = 1.0 / (1.19 / cosD + 0.36 * cosD);
    float offset = middle * (1.0 + bend * (0.6 - 0.8 * cosPhi));
    float entry = schlick(0.046, cosD * sqrt(saturate(1.0 - offset * offset)));
    float3 through = along.y * exp(-3.65 * cosPhi - 3.98) * square(1.0 - entry) * pow(body, 0.5 * sqrt(saturate(1.0 - square(offset * bend))) / cosD);
    // Neighbours catch the light at different heights, which is what makes a head of hair read as strands.
    float broken = mix(0.25, 1.35, s.single) * mix(0.55, 1.0, s.combed);
    // There is a head behind the hair. Light comes round it only at the rim, and through loose hair, not painted hair.
    float facing = dot(s.smoothNormal, L), rim = 1.0 - saturate(abs(dot(s.smoothNormal, s.view)));
    float loose = s.model == MATERIAL_HAIR ? smoothstep(0.35, 0.9, rim) : 0.0;
    return (outside + inside * 1.5) * broken * max(smoothstep(-0.2, 0.35, facing), loose * 0.6) + through * 0.6 * loose;
}

struct LightResult {
    float3 diffuse;
    float3 specular;
};

// How much of a glossy reflection the glowing face fills. `fill` is the share of the hemisphere that the face would cover if
// it were small, and `wide` its half diagonal over the distance, squared. Next to a soft reflection most lamps are small, and
// then one direction says the same as four corners, for a tenth of the work.
inline float glossOf(
    constant LightUniforms& light, float3 position, float3 L, float fill, float wide, thread const SpecularFrame& frame, texture2d<float> table2
) {
    float3 way = frame.transform * L;
    float shrink = rsqrt(dot(way, way));
    if (wide * frame.stretch * shrink * shrink < 0.1) {
        float share = fill * frame.determinant * shrink * shrink * shrink * saturate(way.z * shrink);
        return share / (1.0 + share);
    }
    float3 g = formFactor(quadOf(light, position), frame.transform);
    float gloss = length(g);
    g = dot(g, way) < 0.0 ? -g : g;
    return horizonClip(g.z / max(gloss, 1e-6), gloss, table2) * gloss;
}

template <int looks, int taps>
inline LightResult evaluateLight(
    constant LightUniforms& light, thread const Surface& s, thread const SpecularFrame& frame,
    depth2d_array<float> shadows, texture2d<float> table2, ShadowQuery query
) {
    LightResult r = { float3(0.0), float3(0.0) };
    if (light.direction.w == LIGHT_KIND_SUN) {
        float3 L = -light.direction.xyz;
        float3 response = diffuseResponse(s, L, 0.0, table2);
        if ((all(response <= 0.0) && s.hair <= 0.0) || query.sun <= 0.0) { return r; }
        float visible = shadowVisibility<looks, taps>(light, s.position, s.smoothNormal, shadows, query.rotation) * query.sun;
        if (visible <= 0.0) { return r; }
        // radiance.rgb holds illuminance / pi, so diffuse matches the panels below.
        r.diffuse = light.radiance.rgb * response * visible;
        float3 H = normalize(L + s.view);
        float NoH = saturate(dot(s.normal, H)), NoL = saturate(dot(s.normal, L)), NoV = saturate(dot(s.normal, s.view)) + 1e-4;
        float a = max(square(s.roughness), 0.004), a2 = a * a;
        float d = a2 / (kPi * square(NoH * NoH * (a2 - 1.0) + 1.0));
        float visibility = 0.5 / (NoL * sqrt(NoV * NoV * (1.0 - a2) + a2) + NoV * sqrt(NoL * NoL * (1.0 - a2) + a2) + 1e-5);
        float3 fresnel = s.f0 + (1.0 - s.f0) * pow(1.0 - saturate(dot(s.view, H)), 5.0);
        r.specular = light.radiance.rgb * kPi * min(d * visibility, 400.0) * fresnel * NoL * visible;
        if (s.hair > 0.0) { r.specular = mix(r.specular, light.radiance.rgb * kPi * strandResponse(s, L, 0.0) * visible, s.hair); }
        return r;
    }

    float3 toLight = light.position.xyz - s.position;
    float distanceSquared = dot(toLight, toLight);
    if (distanceSquared > light.position.w * light.position.w) { return r; }
    float3 L = toLight * rsqrt(distanceSquared);
    float shape = beamShape(light, -L) * rangeFade(distanceSquared, light.position.w);
    if (shape <= 0.0005) { return r; }
    float facing = light.direction.w == LIGHT_KIND_PANEL ? dot(light.direction.xyz, -L) : 1.0;
    if (facing <= 0.0) { return r; }

    // From far enough away a lamp is a point that has a size. Only a near one needs its four corners.
    float fill = 4.0 * light.right.w * light.up.w * facing / (kPi * distanceSquared);
    float wide = (square(light.right.w) + square(light.up.w)) / distanceSquared;
    float size = fill / (1.0 + fill);
    float3 way = L;
    if (wide > 0.12) {
        float3 f = formFactor(quadOf(light, s.position), float3x3(1.0));
        size = length(f);
        // The winding decides the sign, so point the vector at the light instead of trusting it.
        way = f * ((dot(f, L) < 0.0 ? -1.0 : 1.0) / max(size, 1e-6));
    }
    float3 response = diffuseResponse(s, way, size, table2);

    // A surface that looks away can still shine at its edge. For every other one the shadow decides first: in the dark
    // there is nothing to work out.
    bool looksAway = all(response <= 1e-6) && s.hair <= 0.0;
    float specular = looksAway ? glossOf(light, s.position, L, fill, wide, frame, table2) : 0.0;
    if (looksAway && specular <= 1e-6) { return r; }
    float visible = shadowVisibility<looks, taps>(light, s.position, s.smoothNormal, shadows, query.rotation);
    if (visible <= 0.0) { return r; }
    if (!looksAway) { specular = glossOf(light, s.position, L, fill, wide, frame, table2); }
    r.diffuse = light.radiance.rgb * response * shape * visible;
    r.specular = light.radiance.rgb * specular * frame.scale * shape * visible;
    if (s.hair > 0.0) {
        float3 shine = kPi * size * strandResponse(s, way, 0.5 * sqrt(size));
        r.specular = mix(r.specular, light.radiance.rgb * shine * shape * visible, s.hair);
    }
    r.specular *= light.beam.z;
    return r;
}

// Illuminance (divided by pi, like everything here) on a bare surface: used by bounce light and light meters.
inline float3 plainIrradiance(
    constant LightUniforms& light, float3 position, float3 normal, depth2d_array<float> shadows,
    texture2d<float> table2, bool soft, float rotation
) {
    float3 L;
    float3 amount;
    if (light.direction.w == LIGHT_KIND_SUN) {
        L = -light.direction.xyz;
        amount = light.radiance.rgb * saturate(dot(normal, L));
    } else {
        float3 toLight = light.position.xyz - position;
        float distanceSquared = dot(toLight, toLight);
        if (distanceSquared > light.position.w * light.position.w) { return 0.0; }
        L = toLight * rsqrt(distanceSquared);
        if (light.direction.w == LIGHT_KIND_PANEL && dot(light.direction.xyz, -toLight) <= 0.0) { return 0.0; }
        float shape = beamShape(light, -L) * rangeFade(distanceSquared, light.position.w);
        float3 f = formFactor(quadOf(light, position), float3x3(1.0));
        f = dot(f, L) < 0.0 ? -f : f;
        float size = length(f);
        amount = light.radiance.rgb * shape * horizonClip(dot(normal, f / max(size, 1e-6)), size, table2) * size;
    }
    if (all(amount <= 1e-7)) { return 0.0; }
    return amount * (soft ? shadowVisibility<12, 24>(light, position, normal, shadows, rotation)
                          : shadowHard(light, position + normal * 0.03, shadows));
}

inline ProbeSample sampleProbes(
    constant FrameUniforms& frame, float3 position, float3 normal,
    texture3d<float> red, texture3d<float> green, texture3d<float> blue
) {
    // Step off the surface so a wall does not read the probes behind it.
    float3 cell = (position + normal * 0.25 - frame.probeOrigin.xyz) * frame.probeOrigin.w;
    float3 uvw = (cell + 0.5) / frame.probeCount.xyz;
    ProbeSample p;
    p.red = red.sample(linearClamp, uvw, level(0)) * frame.probeCount.w;
    p.green = green.sample(linearClamp, uvw, level(0)) * frame.probeCount.w;
    p.blue = blue.sample(linearClamp, uvw, level(0)) * frame.probeCount.w;
    float share = roomShare(frame, position + normal * 0.25);
    if (share < 1.0) {
        // The hall is the same in every direction: a little light that has been everywhere.
        float3 even = frame.hallLight.rgb / 0.282095;
        p.red = mix(float4(even.r, 0.0, 0.0, 0.0), p.red, share);
        p.green = mix(float4(even.g, 0.0, 0.0, 0.0), p.green, share);
        p.blue = mix(float4(even.b, 0.0, 0.0, 0.0), p.blue, share);
    }
    return p;
}

#endif
