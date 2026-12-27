// Compute work: skinning, bounce light, light meters, sky and reflections.
#include "Lighting.h"

kernel void skinVertices(
    uint id [[thread_position_in_grid]],
    const device SkinnedVertex* source [[buffer(0)]],
    device StageVertex* target [[buffer(1)]],
    const device float4x4* bones [[buffer(2)]],
    const device packed_float3* morphs [[buffer(3)]],
    constant SkinUniforms& skin [[buffer(4)]]
) {
    if (id >= skin.vertexCount) { return; }
    const device SkinnedVertex& v = source[id];
    float3 position = float3(v.px, v.py, v.pz);
    if (id >= skin.morphStart && id < skin.morphStart + skin.morphCount) {
        position += float3(morphs[id - skin.morphStart]);
    }
    uint4 joints = (uint4(v.joints) >> uint4(0, 8, 16, 24)) & 0xff;
    float4 weights = unpack_unorm4x8_to_float(v.weights);
    weights /= max(dot(weights, float4(1.0)), 1e-4);
    float4x4 m = bones[joints.x] * weights.x + bones[joints.y] * weights.y + bones[joints.z] * weights.z + bones[joints.w] * weights.w;
    float3x3 rotation = float3x3(m[0].xyz, m[1].xyz, m[2].xyz);
    float3 world = (m * float4(position, 1.0)).xyz;
    float4 tangent = unpackDirection(v.tangent);
    float3 normal = normalize(rotation * unpackDirection(v.normal).xyz);
    float3 along = normalize(rotation * tangent.xyz + 1e-6);

    device StageVertex& out = target[id];
    out.px = world.x;
    out.py = world.y;
    out.pz = world.z;
    out.normal = (packDirection(normal, 1.0) & 0x3fffffff) | (v.normal & 0xc0000000);  // the spare bits stay: see `shut` in Surface.metal
    out.tangent = packDirection(along, tangent.w);
    out.u = v.u;
    out.v = v.v;
}

// MARK: Bounce light
// The set is sampled in advance as small patches (surfels), and each probe knows which patches it can see. Every
// frame the patches are lit by the real lights and the probes gather them, so moving a lamp moves its bounce too.

kernel void lightSurfels(
    uint id [[thread_position_in_grid]],
    const device Surfel* surfels [[buffer(0)]],
    device float4* radiance [[buffer(1)]],
    constant RadiosityUniforms& radiosity [[buffer(2)]],
    constant FrameUniforms& frame [[buffer(3)]],
    constant LightUniforms* lights [[buffer(4)]],
    texture2d<float> table2 [[texture(4)]],
    depth2d_array<float> shadows [[texture(5)]],
    texture3d<float> probeRed [[texture(6)]],
    texture3d<float> probeGreen [[texture(7)]],
    texture3d<float> probeBlue [[texture(8)]]
) {
    if (id >= radiosity.surfelCount) { return; }
    float3 position = surfels[id].position.xyz, normal = surfels[id].normal.xyz;
    float3 received = 0.0;
    for (int i = 0; i < frame.lightCount; ++i) {
        received += plainIrradiance(lights[i], position, normal, shadows, table2, false, 0.0);
    }
    ProbeSample p = sampleProbes(frame, position, normal, probeRed, probeGreen, probeBlue);
    received += irradiance(p, normal) / kPi;
    float3 out = received * surfels[id].albedo.rgb / frame.probeCount.w;
    out += surfels[id].albedo.rgb * surfels[id].normal.w * frame.exposure / frame.probeCount.w;
    radiance[id] = float4(mix(radiance[id].rgb, out, radiosity.skyColor.w), 1.0);
}

inline float3 rayDirection(uint index, uint count) {
    float z = 1.0 - (2.0 * float(index) + 1.0) / float(count);
    float r = sqrt(saturate(1.0 - z * z)), theta = float(index) * 2.39996323;
    return float3(r * cos(theta), z, r * sin(theta));
}

kernel void gatherProbes(
    uint id [[thread_position_in_grid]],
    const device uint* hits [[buffer(0)]],
    const device float4* radiance [[buffer(1)]],
    constant RadiosityUniforms& radiosity [[buffer(2)]],
    constant FrameUniforms& frame [[buffer(3)]],
    texture3d<float, access::write> red [[texture(0)]],
    texture3d<float, access::write> green [[texture(1)]],
    texture3d<float, access::write> blue [[texture(2)]]
) {
    if (id >= radiosity.probeCount) { return; }
    float4 r = 0.0, g = 0.0, b = 0.0;
    uint rays = radiosity.raysPerProbe;
    for (uint i = 0; i < rays; ++i) {
        uint hit = hits[id * rays + i];
        float3 d = rayDirection(i, rays);
        float3 light;
        if (hit == 0xffffffffu) {
            light = mix(radiosity.groundColor.rgb, radiosity.skyColor.rgb, smoothstep(-0.1, 0.25, d.y));
        } else if (hit == 0xfffffffeu) {
            light = 0.0;
        } else {
            light = radiance[hit].rgb;
        }
        float4 basis = float4(0.282095, 0.488603 * d);
        r += basis * light.r;
        g += basis * light.g;
        b += basis * light.b;
    }
    float weight = 4.0 * kPi / float(rays);
    uint3 count = uint3(frame.probeCount.xyz);
    uint3 cell = uint3(id % count.x, (id / count.x) % count.y, id / (count.x * count.y));
    red.write(r * weight, cell);
    green.write(g * weight, cell);
    blue.write(b * weight, cell);
}

// An incident light meter: what falls on a point, lamp by lamp, in lux.
kernel void readMeters(
    uint id [[thread_position_in_grid]],
    const device MeterPoint* points [[buffer(0)]],
    device MeterReading* readings [[buffer(1)]],
    constant uint& count [[buffer(2)]],
    constant FrameUniforms& frame [[buffer(3)]],
    constant LightUniforms* lights [[buffer(4)]],
    texture2d<float> table2 [[texture(4)]],
    depth2d_array<float> shadows [[texture(5)]],
    texture3d<float> probeRed [[texture(6)]],
    texture3d<float> probeGreen [[texture(7)]],
    texture3d<float> probeBlue [[texture(8)]]
) {
    if (id >= count) { return; }
    float3 position = points[id].position.xyz, normal = normalize(points[id].normal.xyz);
    float toLux = kPi / frame.exposure;
    float3 direct = 0.0;
    device MeterReading& out = readings[id];
    for (int i = 0; i < STAGE_MAX_LIGHTS; ++i) {
        float3 e = 0.0;
        if (i < frame.lightCount) { e = plainIrradiance(lights[i], position, normal, shadows, table2, true, 0.4) * toLux; }
        out.perLight[i] = luminance(e);
        direct += e;
    }
    float3 bounce = frame.ambient.rgb * toLux;
    if (frame.flags & FRAME_HAS_PROBES) {
        ProbeSample p = sampleProbes(frame, position, normal, probeRed, probeGreen, probeBlue);
        bounce += irradiance(p, normal) / frame.exposure;
    }
    out.direct = float4(direct, luminance(direct + bounce));
    out.bounce = float4(bounce, luminance(bounce));
}

// MARK: Sky

constant float kGround = 6360000.0;
constant float kTop = 6420000.0;
constant float3 kRayleigh = float3(5.802, 13.558, 33.1) * 1e-6;
constant float3 kOzone = float3(0.650, 1.881, 0.085) * 1e-6;
constant float kMie = 3.996e-6;

inline float sphereExit(float3 origin, float3 direction, float radius) {
    float b = dot(origin, direction), c = dot(origin, origin) - radius * radius;
    float d = b * b - c;
    return d < 0.0 ? -1.0 : -b + sqrt(d);
}

inline float3 airDensity(float height) {
    return float3(exp(-height / 8000.0), exp(-height / 1200.0), max(0.0, 1.0 - abs(height - 25000.0) / 15000.0));
}

inline float3 airTransmittance(float3 origin, float3 direction) {
    float3 toGround = origin + direction * max(0.0, -dot(origin, direction));
    if (dot(origin, direction) < 0.0 && length(toGround) < kGround) { return 0.0; }
    float distance = sphereExit(origin, direction, kTop);
    float3 depth = 0.0;
    for (int i = 0; i < 8; ++i) {
        float3 p = origin + direction * distance * (float(i) + 0.5) / 8.0;
        depth += airDensity(length(p) - kGround) * distance / 8.0;
    }
    return exp(-(kRayleigh * depth.x + kMie * 1.11 * depth.y + kOzone * depth.z));
}

inline float cloudNoise(float3 p) {
    float3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = mix(mix(hash13(i), hash13(i + float3(1, 0, 0)), f.x), mix(hash13(i + float3(0, 1, 0)), hash13(i + float3(1, 1, 0)), f.x), f.y);
    float b = mix(mix(hash13(i + float3(0, 0, 1)), hash13(i + float3(1, 0, 1)), f.x),
                  mix(hash13(i + float3(0, 1, 1)), hash13(i + float3(1, 1, 1)), f.x), f.y);
    return mix(a, b, f.z);
}

inline float clouds(float2 p) {
    float n = 0.0, amplitude = 0.5;
    for (int i = 0; i < 5; ++i) {
        n += amplitude * cloudNoise(float3(p, 3.7 + float(i)));
        p = p * 2.03 + 17.3;
        amplitude *= 0.5;
    }
    return n;
}

// Latitude-longitude panorama in thousands of cd/m².
kernel void paintSky(
    uint2 id [[thread_position_in_grid]], constant SkyUniforms& sky [[buffer(0)]],
    texture2d<float, access::write> panorama [[texture(0)]]
) {
    uint2 size = uint2(panorama.get_width(), panorama.get_height());
    if (any(id >= size)) { return; }
    float2 uv = (float2(id) + 0.5) / float2(size);
    float longitude = uv.x * 2.0 * kPi, latitude = (0.5 - uv.y) * kPi;
    float3 direction = float3(cos(latitude) * sin(longitude), sin(latitude), -cos(latitude) * cos(longitude));
    bool below = direction.y < 0.0;
    direction = normalize(float3(direction.x, max(direction.y, 0.002), direction.z));

    float3 origin = float3(0.0, kGround + 300.0, 0.0);
    float distance = min(sphereExit(origin, direction, kTop), 400000.0);
    float cosine = dot(direction, sky.sun.xyz);
    float rayleighPhase = 3.0 / (16.0 * kPi) * (1.0 + cosine * cosine);
    float g = 0.8;
    float miePhase = 3.0 / (8.0 * kPi) * ((1.0 - g * g) * (1.0 + cosine * cosine)) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * cosine, 1.5));
    float3 light = 0.0, depth = 0.0;
    float previous = 0.0;
    for (int i = 0; i < 24; ++i) {
        float t = distance * square((float(i) + 1.0) / 24.0), step = t - previous;
        float3 p = origin + direction * (previous + step * 0.5);
        previous = t;
        float3 density = airDensity(length(p) - kGround);
        depth += density * step;
        float3 through = exp(-(kRayleigh * depth.x + kMie * 1.11 * depth.y + kOzone * depth.z));
        float3 sun = airTransmittance(p, sky.sun.xyz);
        float3 scattered = kRayleigh * density.x * rayleighPhase + kMie * density.y * miePhase;
        // Light that has bounced more than once inside the air, roughly even in every direction.
        float3 again = (kRayleigh * density.x + kMie * density.y) * 0.035 * smoothstep(-0.12, 0.25, sky.sun.y);
        light += through * (sun * scattered + again) * step;
    }
    light *= sky.sun.w * float3(1.0, 0.975, 0.94);
    light += sky.night.rgb * mix(1.0, 0.25, saturate(direction.y * 2.0));

    if (sky.night.w > 0.0) {
        float2 plane = direction.xz / (direction.y + 0.18) * 1.7;
        float density = clouds(plane + clouds(plane * 0.6) * 0.8);
        float cover = smoothstep(0.62 - 0.4 * sky.night.w, 0.86 - 0.2 * sky.night.w, density) * smoothstep(0.0, 0.16, direction.y);
        float3 sun = airTransmittance(origin + float3(0, 3000, 0), sky.sun.xyz) * sky.sun.w;
        float silver = 0.045 + 0.5 * pow(saturate(cosine), 24.0) + 0.05 * pow(saturate(cosine), 3.0);
        float3 lit = sun * silver * (1.25 - density) + light * 0.55 + sky.night.rgb * 1.5;
        light = mix(light, lit, cover * 0.85);
    }
    if (below) { light *= mix(1.0, 0.35, smoothstep(0.02, 0.5, -latitude)); }
    panorama.write(float4(light, 1.0), id);
}

// MARK: Reflections

inline float3 cubeDirection(uint face, float2 uv) {
    float2 p = uv * 2.0 - 1.0;
    switch (face) {
        case 0: return normalize(float3(1.0, -p.y, -p.x));
        case 1: return normalize(float3(-1.0, -p.y, p.x));
        case 2: return normalize(float3(p.x, 1.0, p.y));
        case 3: return normalize(float3(p.x, -1.0, -p.y));
        case 4: return normalize(float3(p.x, -p.y, 1.0));
        default: return normalize(float3(-p.x, -p.y, -1.0));
    }
}

kernel void prefilterReflections(
    uint2 id [[thread_position_in_grid]], constant PrefilterUniforms& filter [[buffer(0)]],
    texturecube<float> source [[texture(0)]], texture2d<float, access::write> target [[texture(1)]]
) {
    if (any(id >= filter.size)) { return; }
    float3 n = cubeDirection(filter.face, (float2(id) + 0.5) / float(filter.size));
    float3 up = abs(n.y) < 0.99 ? float3(0, 1, 0) : float3(1, 0, 0);
    float3 tangent = normalize(cross(up, n)), bitangent = cross(n, tangent);
    float a = square(filter.roughness);
    float3 sum = 0.0;
    float total = 0.0;
    for (uint i = 0; i < filter.samples; ++i) {
        float2 xi = float2((float(i) + 0.5) / float(filter.samples), fract(float(i) * 0.61803398875 + hash12(float2(id)) * 0.35));
        float cosine = sqrt((1.0 - xi.x) / (1.0 + (a * a - 1.0) * xi.x)), sine = sqrt(1.0 - cosine * cosine);
        float phi = 2.0 * kPi * xi.y;
        float3 h = tangent * sine * cos(phi) + bitangent * sine * sin(phi) + n * cosine;
        float3 l = 2.0 * dot(n, h) * h - n;
        float weight = dot(n, l);
        if (weight > 0.0) {
            float3 c = source.sample(linearClamp, l, level(filter.roughness * 3.0)).rgb;
            sum += min(c, 400.0) * weight;
            total += weight;
        }
    }
    target.write(float4(sum / max(total, 1e-4), 1.0), id);
}
