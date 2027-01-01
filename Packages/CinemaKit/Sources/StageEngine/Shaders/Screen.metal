// Passes that work on the rendered image: contact shadows, reflections, haze, compositing and anti-aliasing.
#include "Lighting.h"

vertex FullScreen fullScreenVertex(uint id [[vertex_id]]) {
    FullScreen out;
    float2 p = float2((id << 1) & 2, id & 2);
    out.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    out.uv = float2(p.x, 1.0 - p.y);
    return out;
}

fragment float4 copyFragment(FullScreen in [[stage_in]], texture2d<float> source [[texture(0)]]) {
    return source.sample(linearClamp, in.uv, level(0));
}

// MARK: Ambient occlusion

fragment float4 occlusionFragment(
    FullScreen in [[stage_in]], constant ScreenUniforms& screen [[buffer(0)]], constant FrameUniforms& frame [[buffer(3)]],
    texture2d<float> normals [[texture(0)]], depth2d<float> depths [[texture(1)]]
) {
    float depth = depths.sample(nearestClamp, in.uv);
    if (depth <= 0.0) { return 1.0; }
    float3 p = worldPosition(in.uv, depth, frame.inverseViewProjection);
    float3 n = decodeNormal(normals.sample(nearestClamp, in.uv).xy);
    float z = linearDepth(depth, screen.nearPlane);
    float radius = screen.radius;
    float2 reach = min(radius * screen.strength / z, 0.12) * float2(1.0, screen.resolution.x / screen.resolution.y);
    float rotation = interleavedNoise(in.position.xy, screen.frameIndex) * 2.0 * kPi;
    const int taps = 12;
    float sum = 0.0;
    for (int i = 0; i < taps; ++i) {
        float2 uv = in.uv + vogelDisk(i, taps, rotation) * reach;
        float d = depths.sample(nearestClamp, uv);
        if (d <= 0.0) { continue; }
        float3 v = worldPosition(uv, d, frame.inverseViewProjection) - p;
        float vv = dot(v, v), vn = dot(v, n) - 0.006 * z;
        float f = max(radius * radius - vv, 0.0) / (radius * radius);
        sum += f * f * max(vn / (sqrt(vv) + 0.02), 0.0);
    }
    return saturate(1.0 - sum * 2.1 / float(taps));
}

// MARK: Screen-space reflections

fragment float4 reflectionFragment(
    FullScreen in [[stage_in]], constant ScreenUniforms& screen [[buffer(0)]], constant FrameUniforms& frame [[buffer(3)]],
    texture2d<float> normals [[texture(0)]], depth2d<float> depths [[texture(1)]], texture2d<float> history [[texture(2)]]
) {
    float depth = depths.sample(nearestClamp, in.uv);
    if (depth <= 0.0) { return 0.0; }
    float4 encoded = normals.sample(nearestClamp, in.uv);
    float roughness = encoded.z;
    if (roughness > 0.5) { return 0.0; }
    float3 n = decodeNormal(encoded.xy);
    float3 p = worldPosition(in.uv, depth, frame.inverseViewProjection);
    float3 v = normalize(p - frame.cameraPosition.xyz);
    float noise = interleavedNoise(in.position.xy, screen.frameIndex);
    float2 jitter = float2(noise, fract(noise * 7.13 + 0.37)) - 0.5;
    float3 side = normalize(cross(n, abs(n.y) < 0.9 ? float3(0, 1, 0) : float3(1, 0, 0)));
    float3 lobe = normalize(n + (side * jitter.x + cross(n, side) * jitter.y) * roughness * roughness * 1.6);
    float3 r = reflect(v, lobe);
    float z = linearDepth(depth, screen.nearPlane);
    float3 origin = p + n * 0.01 * max(1.0, z * 0.4);

    const int steps = 30;
    float reach = 14.0, last = 0.0;
    for (int i = 0; i < steps; ++i) {
        float t = reach * pow((float(i) + 0.2 + noise * 0.8) / float(steps), 2.0) + 0.01;
        float4 clip = frame.viewProjection * float4(origin + r * t, 1.0);
        if (clip.w <= screen.nearPlane) { break; }
        float2 uv = clip.xy / clip.w * float2(0.5, -0.5) + 0.5;
        if (any(uv < 0.0) || any(uv > 1.0)) { break; }
        float scene = linearDepth(depths.sample(nearestClamp, uv), screen.nearPlane);
        float behind = clip.w - scene;
        if (behind > 0.0 && behind < 0.12 + (t - last) * 1.3) {
            float low = last, high = t;
            for (int k = 0; k < 5; ++k) {
                float middle = (low + high) * 0.5;
                clip = frame.viewProjection * float4(origin + r * middle, 1.0);
                uv = clip.xy / clip.w * float2(0.5, -0.5) + 0.5;
                scene = linearDepth(depths.sample(nearestClamp, uv), screen.nearPlane);
                if (clip.w > scene) { high = middle; } else { low = middle; }
            }
            float2 edge = smoothstep(0.0, 0.12, uv) * smoothstep(0.0, 0.12, 1.0 - uv);
            float confidence = edge.x * edge.y * smoothstep(0.5, 0.25, roughness) * saturate(1.0 - t / reach * 0.7);
            float4 old = frame.previousViewProjection * float4(origin + r * high, 1.0);
            float2 oldUV = old.xy / old.w * float2(0.5, -0.5) + 0.5;
            float3 color = history.sample(linearClamp, oldUV, level(0)).rgb * screen.exposureRatio;
            // One ray out of a few hits the flame of a candle. On brushed metal that is a glow and no spark, and whatever is too bright keeps its colour.
            float most = mix(60.0, 2.5, smoothstep(0.08, 0.34, roughness));
            color *= min(1.0, most / max(max(color.r, max(color.g, color.b)), 1e-4));
            return float4(color, confidence);
        }
        last = t;
    }
    return 0.0;
}

// MARK: Haze

fragment float4 hazeFragment(
    FullScreen in [[stage_in]], constant ScreenUniforms& screen [[buffer(0)]], constant FrameUniforms& frame [[buffer(3)]],
    constant LightUniforms* lights [[buffer(4)]], depth2d<float> depths [[texture(1)]],
    depth2d_array<float> shadows [[texture(5)]],
    texture3d<float> probeRed [[texture(6)]], texture3d<float> probeGreen [[texture(7)]], texture3d<float> probeBlue [[texture(8)]]
) {
    float depth = depths.sample(nearestClamp, in.uv);
    float3 origin = frame.cameraPosition.xyz;
    float3 end = worldPosition(in.uv, max(depth, 1e-5), frame.inverseViewProjection);
    float distance = min(length(end - origin), screen.radius);
    float3 direction = normalize(end - origin);
    const int steps = int(screen.strength);
    float noise = interleavedNoise(in.position.xy, screen.frameIndex);
    float g = frame.hazeAnisotropy;
    float3 light = 0.0;
    float through = 1.0;
    float stepLength = distance / float(steps);
    for (int i = 0; i < steps; ++i) {
        float3 p = origin + direction * (float(i) + noise) * stepLength;
        float density = frame.haze.w * exp(-max(p.y, 0.0) * frame.hazeHeight);
        // Smoke is made for the set. Little of it drifts out into the hall.
        if (frame.roomLow.w > 0.0) { density *= mix(0.16, 1.0, roomShare(frame, p)); }
        // Smoke is never perfectly even.
        density *= 0.75 + 0.5 * (sin(p.x * 1.7 + frame.cameraPosition.w * 0.21) * sin(p.y * 2.3 - frame.cameraPosition.w * 0.13) * sin(p.z * 1.9 + 0.7) * 0.5 + 0.5);
        float3 scattered = 0.0;
        for (int k = 0; k < frame.lightCount; ++k) {
            constant LightUniforms& l = lights[k];
            if (l.radiance.w <= 0.0) { continue; }
            float3 toLight, radiance;
            if (l.direction.w == LIGHT_KIND_SUN) {
                toLight = -l.direction.xyz;
                radiance = l.radiance.rgb * kPi * roomShare(frame, p);
            } else {
                toLight = l.position.xyz - p;
                float dd = dot(toLight, toLight);
                if (dd > l.position.w * l.position.w) { continue; }
                toLight *= rsqrt(max(dd, 1e-4));
                float area = 4.0 * l.right.w * l.up.w;
                float facing = l.direction.w == LIGHT_KIND_OMNI ? 0.785 : max(dot(l.direction.xyz, -toLight), 0.0);
                float solidAngle = area * facing / (dd + area * 0.32);
                radiance = l.radiance.rgb * solidAngle * beamShape(l, -toLight) * rangeFade(dd, l.position.w);
            }
            if (all(radiance < 1e-5)) { continue; }
            float c = dot(direction, toLight);
            float turn = 1.0 + g * g - 2.0 * g * c, phase = (1.0 - g * g) / (4.0 * kPi * turn * sqrt(turn));
            scattered += radiance * l.radiance.w * phase * shadowHard(l, p, shadows);
        }
        if (frame.flags & FRAME_HAS_PROBES) {
            ProbeSample s = sampleProbes(frame, p, float3(0.0), probeRed, probeGreen, probeBlue);
            scattered += float3(s.red.x, s.green.x, s.blue.x) * 0.282095;
        } else {
            scattered += frame.ambient.rgb;
        }
        float fade = exp(-density * stepLength);
        light += through * scattered * frame.haze.rgb * (1.0 - fade);
        through *= fade;
    }
    return float4(light, through);
}

// MARK: Composite

inline float3 skyTowards(texture2d<float> sky, float3 d) {
    float2 uv = float2(fract(atan2(d.x, -d.z) / (2.0 * kPi)), 0.5 - asin(clamp(d.y, -1.0, 1.0)) / kPi);
    return sky.sample(linearRepeat, uv, level(0)).rgb;
}

// Background of a reflection capture.
fragment float4 captureSkyFragment(
    FullScreen in [[stage_in]], constant FrameUniforms& frame [[buffer(3)]], texture2d<float> sky [[texture(7)]]
) {
    float3 d = normalize(worldPosition(in.uv, 1e-5, frame.inverseViewProjection) - frame.cameraPosition.xyz);
    return float4(skyTowards(sky, d) * frame.sunDirection.w * frame.reflectionCentre.w, 1.0);
}

fragment float4 compositeFragment(
    FullScreen in [[stage_in]], constant ScreenUniforms& screen [[buffer(0)]], constant FrameUniforms& frame [[buffer(3)]],
    texture2d<float> directTexture [[texture(0)]], texture2d<float> ambientTexture [[texture(1)]],
    texture2d<float> normals [[texture(2)]], depth2d<float> depths [[texture(3)]],
    texture2d<float> occlusion [[texture(4)]], texture2d<float> reflected [[texture(5)]],
    texture2d<float> haze [[texture(6)]], texture2d<float> sky [[texture(7)]],
    texturecube<float> room [[texture(9)]]
) {
    uint2 pixel = uint2(in.position.xy);
    float4 direct = directTexture.read(pixel);
    float depth = depths.read(pixel);
    float z = linearDepth(depth, screen.nearPlane);
    float3 color;
    if (depth <= 0.0) {
        color = 0.0;
        if (frame.flags & FRAME_HAS_SKY) {
            float3 d = normalize(worldPosition(in.uv, 1e-5, frame.inverseViewProjection) - frame.cameraPosition.xyz);
            color = skyTowards(sky, d) * frame.sunDirection.w;
            // The disc itself: half a degree wide and bright enough to flare.
            float disc = smoothstep(0.99996, 0.999985, dot(d, frame.sunDirection.xyz));
            color += disc * color * 900.0;
        }
    } else {
        float2 size = float2(occlusion.get_width(), occlusion.get_height());
        float ao = 0.0, total = 0.0;
        float2 base = in.uv * size - 0.5, corner = floor(base);
        for (int y = 0; y <= 1; ++y) {
            for (int x = 0; x <= 1; ++x) {
                float2 at = (corner + float2(x, y) + 0.5) / size;
                float2 blend = 1.0 - abs(base - corner - float2(x, y));
                float other = linearDepth(depths.sample(nearestClamp, at), screen.nearPlane);
                float w = (blend.x * blend.y + 0.02) * exp(-abs(other - z) / (0.03 * z + 0.01));
                ao += occlusion.sample(nearestClamp, at).r * w;
                total += w;
            }
        }
        ao = total > 1e-4 ? ao / total : 1.0;
        float3 ambient = ambientTexture.read(pixel).rgb;
        color = direct.rgb * mix(1.0, ao, 0.25) + ambient * ao;

        float4 mirror = reflected.sample(linearClamp, in.uv, level(0));
        if (mirror.a > 0.0) {
            float4 encoded = normals.read(pixel);
            float3 n = decodeNormal(encoded.xy);
            float3 p = worldPosition(in.uv, depth, frame.inverseViewProjection);
            float3 r = reflect(normalize(p - frame.cameraPosition.xyz), n);
            float3 fallback = 0.0;
            if (frame.flags & FRAME_HAS_REFLECTIONS) {
                // The same view of the room that the surface was given, from where it stands.
                float3 furthest = max((frame.reflectionMax.xyz - p) / r, (frame.reflectionMin.xyz - p) / r);
                float travel = min(min(furthest.x, furthest.y), furthest.z);
                float3 direction = p + r * max(travel, 0.01) - frame.reflectionCentre.xyz;
                fallback = room.sample(linearClamp, direction, level(sqrt(encoded.z) * float(STAGE_REFLECTION_MIPS - 1))).rgb * frame.reflectionCentre.w;
                fallback = mix(frame.hallLight.rgb, fallback, roomShare(frame, p));
            }
            // Never take away more than was there, or a shining floor turns black and red.
            float3 taken = min(fallback * direct.a, ambient) * ao;
            color += (mirror.rgb * direct.a - taken) * mirror.a;
        }
    }
    if (frame.haze.w > 0.0) {
        float2 size = float2(haze.get_width(), haze.get_height());
        float2 base = in.uv * size - 0.5, corner = floor(base);
        float4 sum = 0.0;
        float total = 0.0;
        for (int y = 0; y <= 1; ++y) {
            for (int x = 0; x <= 1; ++x) {
                float2 at = (corner + float2(x, y) + 0.5) / size;
                float2 blend = 1.0 - abs(base - corner - float2(x, y));
                float other = linearDepth(depths.sample(nearestClamp, at), screen.nearPlane);
                float w = (blend.x * blend.y + 0.02) * exp(-abs(min(other, 60.0) - min(z, 60.0)) / (0.06 * min(z, 60.0) + 0.02));
                sum += haze.sample(nearestClamp, at) * w;
                total += w;
            }
        }
        sum = total > 1e-4 ? sum / total : haze.sample(linearClamp, in.uv, level(0));
        color = color * sum.a + sum.rgb;
    }
    return float4(min(color, 30000.0), 1.0);
}

// MARK: Temporal anti-aliasing

inline float3 toYCoCg(float3 c) {
    return float3(dot(c, float3(0.25, 0.5, 0.25)), dot(c, float3(0.5, 0.0, -0.5)), dot(c, float3(-0.25, 0.5, -0.25)));
}

inline float3 fromYCoCg(float3 c) { return float3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }

// Compress highlights while averaging so one bright sample cannot flicker.
inline float3 compress(float3 c) { return c / (1.0 + max(c.r, max(c.g, c.b))); }
inline float3 expand(float3 c) { return c / max(1.0 - max(c.r, max(c.g, c.b)), 1e-4); }

inline float3 sampleSharp(texture2d<float> source, float2 uv, float2 size) {
    float2 p = uv * size, centre = floor(p - 0.5) + 0.5, f = p - centre;
    float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    float2 w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f);
    float2 w12 = w1 + w2, t0 = (centre - 1.0) / size, t3 = (centre + 2.0) / size, t12 = (centre + w2 / w12) / size;
    float3 c = source.sample(linearClamp, float2(t12.x, t0.y), level(0)).rgb * w12.x * w0.y;
    c += source.sample(linearClamp, float2(t0.x, t12.y), level(0)).rgb * w0.x * w12.y;
    c += source.sample(linearClamp, t12, level(0)).rgb * w12.x * w12.y;
    c += source.sample(linearClamp, float2(t3.x, t12.y), level(0)).rgb * w3.x * w12.y;
    c += source.sample(linearClamp, float2(t12.x, t3.y), level(0)).rgb * w12.x * w3.y;
    float total = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return max(c / total, 0.0);
}

fragment float4 temporalFragment(
    FullScreen in [[stage_in]], constant ScreenUniforms& screen [[buffer(0)]],
    texture2d<float> current [[texture(0)]], texture2d<float> history [[texture(1)]],
    texture2d<float> velocities [[texture(2)]], depth2d<float> depths [[texture(3)]]
) {
    int2 pixel = int2(in.position.xy), limit = int2(screen.resolution) - 1;
    float3 mean = 0.0, meanSquare = 0.0, centre = 0.0;
    float closest = -1.0;
    int2 closestPixel = pixel;
    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            int2 at = clamp(pixel + int2(x, y), int2(0), limit);
            float3 c = toYCoCg(compress(current.read(uint2(at)).rgb));
            mean += c;
            meanSquare += c * c;
            if (x == 0 && y == 0) { centre = c; }
            float d = depths.read(uint2(at));
            if (d > closest) { closest = d; closestPixel = at; }
        }
    }
    mean /= 9.0;
    float3 deviation = sqrt(max(meanSquare / 9.0 - mean * mean, 0.0));

    float2 velocity;
    if (closest > 0.0) {
        velocity = velocities.read(uint2(closestPixel)).xy;
    } else {
        float4 clip = screen.reprojection * float4(in.uv.x * 2.0 - 1.0, 1.0 - in.uv.y * 2.0, 1e-5, 1.0);
        velocity = in.uv - (clip.xy / clip.w * float2(0.5, -0.5) + 0.5);
    }
    float2 before = in.uv - velocity;
    if (screen.historyWeight <= 0.0 || any(before < 0.0) || any(before > 1.0)) {
        return float4(fromYCoCg(centre).r >= 0.0 ? expand(max(fromYCoCg(centre), 0.0)) : float3(0.0), 1.0);
    }
    float3 old = toYCoCg(compress(sampleSharp(history, before, screen.resolution) * screen.exposureRatio));
    float speed = length(velocity * screen.resolution);
    float3 reach = deviation * mix(1.6, 0.9, saturate(speed * 0.1)) + 0.0015;
    float3 clipped = clamp(old, mean - reach, mean + reach);
    float weight = screen.historyWeight * mix(1.0, 0.86, saturate(speed * 0.06));
    float3 result = mix(centre, clipped, weight);
    return float4(expand(clamp(fromYCoCg(result), 0.0, 0.9999)), 1.0);
}

// Adds one sub-frame of a master render to the running average.
fragment float4 accumulateFragment(
    FullScreen in [[stage_in]], constant float& weight [[buffer(0)]], texture2d<float> source [[texture(0)]]
) {
    return float4(min(source.read(uint2(in.position.xy)).rgb, 4000.0), 1.0) * weight;
}
