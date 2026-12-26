// Maths and materials shared by every shader.
#ifndef Common_h
#define Common_h

#include <metal_stdlib>
#include "ShaderTypes.h"
using namespace metal;

constant float kPi = 3.14159265358979;

constexpr sampler linearClamp(filter::linear, mip_filter::linear, address::clamp_to_edge);
constexpr sampler nearestClamp(filter::nearest, address::clamp_to_edge);
constexpr sampler nearestRepeat(filter::nearest, address::repeat);
constexpr sampler linearRepeat(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(4));

struct FullScreen {
    float4 position [[position]];
    float2 uv;
};

inline float square(float x) { return x * x; }
inline float3 square(float3 x) { return x * x; }

// Unit vectors travel as 10:10:10:2 unsigned integers; the two spare bits hold a sign.
inline float4 unpackDirection(uint packed) {
    float4 v = unpack_unorm10a2_to_float(packed);
    return float4(v.xyz * 2.0 - 1.0, v.w > 0.5 ? 1.0 : -1.0);
}

inline uint packDirection(float3 v, float handedness) {
    return pack_float_to_unorm10a2(float4(v * 0.5 + 0.5, handedness < 0.0 ? 0.0 : 1.0));
}
inline float luminance(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

inline float3 saturateColor(float3 c, float amount) {
    float l = luminance(c);
    return max(l + (c - l) * amount, 0.0);
}

// Interleaved gradient noise: cheap, and temporal filtering resolves it well.
inline float interleavedNoise(float2 pixel, float frame) {
    pixel += 5.588238 * fmod(frame, 64.0);
    return fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715))));
}

inline float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

inline float hash13(float3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

// From one point of the disk below to the next: a turn by the golden angle.
constant float2x2 goldenTurn = float2x2(float2(-0.73736888, 0.67549029), float2(-0.67549029, -0.73736888));

inline float2 vogelDisk(int index, int count, float rotation) {
    float r = sqrt((float(index) + 0.5) / float(count));
    float theta = float(index) * 2.39996323 + rotation;
    return r * float2(cos(theta), sin(theta));
}

// Reversed depth with an infinite far plane: 1 at the near plane, 0 at infinity.
inline float linearDepth(float depth, float nearPlane) { return nearPlane / max(depth, 1e-7); }

inline float2 signNotZero(float2 v) { return select(float2(-1.0), float2(1.0), v >= 0.0); }

inline float2 encodeNormal(float3 n) {
    n /= abs(n.x) + abs(n.y) + abs(n.z);
    float2 e = n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * signNotZero(n.xy);
    return e * 0.5 + 0.5;
}

inline float3 decodeNormal(float2 e) {
    e = e * 2.0 - 1.0;
    float3 n = float3(e, 1.0 - abs(e.x) - abs(e.y));
    if (n.z < 0.0) { n.xy = (1.0 - abs(n.yx)) * signNotZero(n.xy); }
    return normalize(n);
}

inline float3 worldPosition(float2 uv, float depth, float4x4 inverseViewProjection) {
    float4 clip = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, depth, 1.0);
    float4 world = inverseViewProjection * clip;
    return world.xyz / world.w;
}

// Split-sum environment response, Karis' analytic fit.
inline float3 environmentResponse(float3 f0, float roughness, float NoV) {
    float4 r = roughness * float4(-1.0, -0.0275, -0.572, 0.022) + float4(1.0, 0.0425, 1.04, -0.04);
    float a004 = min(r.x * r.x, exp2(-9.28 * NoV)) * r.x + r.y;
    float2 ab = float2(-1.04, 1.04) * a004 + r.zw;
    return f0 * ab.x + ab.y;
}

// Four-band spherical harmonics, one texture per colour channel, stored as (constant, x, y, z).
struct ProbeSample {
    float4 red, green, blue;
};

inline float3 irradiance(thread const ProbeSample& p, float3 n) {
    float4 basis = float4(kPi * 0.282095, (2.0 * kPi / 3.0) * 0.488603 * n);
    return max(float3(dot(p.red, basis), dot(p.green, basis), dot(p.blue, basis)), 0.0);
}

inline float3 radianceTowards(thread const ProbeSample& p, float3 d, float sharpness) {
    float4 basis = float4(0.282095, sharpness * 0.488603 * d);
    return max(float3(dot(p.red, basis), dot(p.green, basis), dot(p.blue, basis)), 0.0);
}

#endif
