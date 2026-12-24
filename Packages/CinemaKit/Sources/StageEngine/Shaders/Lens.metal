// What the glass and the shutter do to the picture: focus blur, motion blur, bloom, streaks and ghosts.
#include "Common.h"

// Signed blur radius in pixels: negative in front of the focus plane, positive behind it.
inline float blurRadius(float depth, constant LensUniforms& lens) {
    float z = linearDepth(depth, lens.nearPlane);
    return clamp(lens.blurScale * (1.0 - lens.focusDistance / z), -lens.maxBlur, lens.maxBlur);
}

fragment float4 focusPrepareFragment(
    FullScreen in [[stage_in]], constant LensUniforms& lens [[buffer(0)]],
    texture2d<float> source [[texture(0)]], depth2d<float> depths [[texture(1)]]
) {
    float2 offsets[4] = { float2(-0.5, -0.5), float2(0.5, -0.5), float2(-0.5, 0.5), float2(0.5, 0.5) };
    float3 colors[4];
    float blurs[4];
    float nearest = 1e6, furthest = -1e6;
    for (int i = 0; i < 4; ++i) {
        float2 uv = in.uv + offsets[i] * lens.texel;
        colors[i] = source.sample(nearestClamp, uv).rgb;
        blurs[i] = blurRadius(depths.sample(nearestClamp, uv), lens);
        nearest = min(nearest, blurs[i]);
        furthest = max(furthest, blurs[i]);
    }
    float blur = abs(nearest) > furthest ? nearest : furthest;
    // Only average what lies at the same depth, or sharp outlines bleed into the blur behind them.
    float3 sum = 0.0;
    float total = 0.0;
    for (int i = 0; i < 4; ++i) {
        float3 c = colors[i];
        float w = exp(-abs(blurs[i] - blur) * 1.5) / (1.0 + max(c.r, max(c.g, c.b)) * 0.15) + 1e-5;
        sum += c * w;
        total += w;
    }
    return float4(sum / total, blur);
}

fragment float4 focusTileFragment(
    FullScreen in [[stage_in]], constant LensUniforms& lens [[buffer(0)]], texture2d<float> prepared [[texture(0)]]
) {
    float2 texel = 1.0 / float2(prepared.get_width(), prepared.get_height());
    float nearBlur = 0.0, anyBlur = 0.0;
    for (int y = 0; y < 8; ++y) {
        for (int x = 0; x < 8; ++x) {
            float blur = prepared.sample(nearestClamp, in.uv + (float2(x, y) - 3.5) * 2.0 * texel).a;
            nearBlur = max(nearBlur, -blur);
            anyBlur = max(anyBlur, abs(blur));
        }
    }
    return float4(nearBlur, anyBlur, 0.0, 1.0);
}

fragment float4 focusSpreadFragment(FullScreen in [[stage_in]], texture2d<float> tiles [[texture(0)]]) {
    float2 texel = 1.0 / float2(tiles.get_width(), tiles.get_height());
    float2 most = 0.0;
    for (int y = -3; y <= 3; ++y) {
        for (int x = -3; x <= 3; ++x) {
            float2 blur = tiles.sample(nearestClamp, in.uv + float2(x, y) * texel).xy;
            // A tile only matters if its blur reaches this far (tiles are 32 full-resolution pixels wide).
            float reach = (max(abs(x), abs(y)) - 1) * 32.0;
            if (blur.x > reach) { most.x = max(most.x, blur.x); }
            if (blur.y > reach) { most.y = max(most.y, blur.y); }
        }
    }
    return float4(most, 0.0, 1.0);
}

// Distance from the centre to the edge of the iris opening in a direction: a circle, or a polygon stopped down.
inline float irisEdge(float angle, float blades, float rotation) {
    if (blades < 3.0) { return 1.0; }
    float sector = 2.0 * kPi / blades;
    float a = fmod(angle + rotation + 64.0 * kPi, sector) - sector * 0.5;
    return mix(cos(sector * 0.5) / cos(a), 1.0, 0.25);
}

fragment float4 focusGatherFragment(
    FullScreen in [[stage_in]], constant LensUniforms& lens [[buffer(0)]],
    texture2d<float> prepared [[texture(0)]], texture2d<float> tiles [[texture(1)]]
) {
    float4 centre = prepared.sample(nearestClamp, in.uv);
    float2 tile = tiles.sample(linearClamp, in.uv, level(0)).xy;
    float reach = max(max(tile.x, abs(centre.a)), min(tile.y, max(centre.a, 0.0)));
    if (reach < 0.7) { return float4(centre.rgb, 0.0); }

    // Towards the edges the barrel cuts into the bokeh, turning discs into cat's eyes.
    float2 fromCentre = (in.uv - 0.5) * float2(lens.resolution.x / lens.resolution.y, 1.0);
    // Each tap stands for the patch of picture around it.
    float mip = clamp(log2(reach * 0.5 * sqrt(kPi / float(lens.taps))), 0.0, 2.0);
    float3 sum = centre.rgb;
    float total = 1.0, cover = 0.0, taken = 0.0;
    for (int i = 0; i < lens.taps; ++i) {
        float r = sqrt((float(i) + 0.5) / float(lens.taps));
        float angle = float(i) * 2.39996323;
        float2 unit = float2(cos(angle), sin(angle)) * r * irisEdge(angle, lens.blades, lens.bladeRotation);
        if (lens.catsEye > 0.0 && length(unit - fromCentre * lens.catsEye) > 1.0) { continue; }
        float2 offset = float2(unit.x / lens.squeeze, unit.y) * reach;
        float2 at = in.uv + offset * lens.texel;
        float4 s = float4(prepared.sample(linearClamp, at, level(mip)).rgb, prepared.sample(linearClamp, at, level(0)).a);
        float distance = r * reach;
        float size = abs(s.a);
        // Something behind this pixel must not smear over it if this pixel is sharp.
        if (s.a > centre.a) { size = min(size, max(abs(centre.a) * 2.0, tile.x > size ? 0.0 : abs(centre.a))); }
        float m = smoothstep(distance - 1.2, distance + 1.2, size);
        float rim = 1.0 + lens.edgeBrightness * smoothstep(0.7, 1.0, distance / max(size, 1.0));
        sum += mix(sum / total, s.rgb * rim, m);
        total += mix(1.0, rim, m);
        cover += (s.a < -0.7 ? m : 0.0);
        taken += 1.0;
    }
    return float4(sum / total, saturate(cover / max(taken, 1.0) * 2.2));
}

// Closes pin-holes between taps so out-of-focus highlights read as solid discs.
fragment float4 focusFillFragment(FullScreen in [[stage_in]], texture2d<float> source [[texture(0)]]) {
    float2 texel = 1.0 / float2(source.get_width(), source.get_height());
    float4 centre = source.sample(nearestClamp, in.uv);
    float4 most = centre, sum = centre;
    float2 ring[8] = { float2(-1, -1), float2(0, -1), float2(1, -1), float2(-1, 0), float2(1, 0), float2(-1, 1), float2(0, 1), float2(1, 1) };
    for (int i = 0; i < 8; ++i) {
        float4 s = source.sample(nearestClamp, in.uv + ring[i] * texel);
        most = max(most, s);
        sum += s;
    }
    return mix(sum / 9.0, most, 0.35);
}

fragment float4 focusBlendFragment(
    FullScreen in [[stage_in]], constant LensUniforms& lens [[buffer(0)]], texture2d<float> source [[texture(0)]],
    texture2d<float> blurred [[texture(1)]], depth2d<float> depths [[texture(2)]]
) {
    float3 sharp = source.sample(nearestClamp, in.uv).rgb;
    float4 soft = blurred.sample(linearClamp, in.uv, level(0));
    float blur = abs(blurRadius(depths.sample(nearestClamp, in.uv), lens));
    float amount = max(smoothstep(0.6, 2.2, blur), soft.a);
    return float4(mix(sharp, soft.rgb, amount), 1.0);
}

// MARK: Motion blur

fragment float4 motionTileFragment(FullScreen in [[stage_in]], constant LensUniforms& lens [[buffer(0)]], texture2d<float> velocities [[texture(0)]]) {
    float2 most = 0.0;
    float longest = 0.0;
    for (int y = 0; y < 8; ++y) {
        for (int x = 0; x < 8; ++x) {
            float2 v = velocities.sample(nearestClamp, in.uv + (float2(x, y) - 3.5) * 2.5 * lens.texel).xy * lens.resolution;
            float l = dot(v, v);
            if (l > longest) { longest = l; most = v; }
        }
    }
    return float4(most, 0.0, 1.0);
}

fragment float4 motionSpreadFragment(FullScreen in [[stage_in]], texture2d<float> tiles [[texture(0)]]) {
    float2 texel = 1.0 / float2(tiles.get_width(), tiles.get_height());
    float2 most = 0.0;
    float longest = 0.0;
    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            float2 v = tiles.sample(nearestClamp, in.uv + float2(x, y) * texel).xy;
            float l = dot(v, v);
            if (l > longest) { longest = l; most = v; }
        }
    }
    return float4(most, 0.0, 1.0);
}

fragment float4 motionBlurFragment(
    FullScreen in [[stage_in]], constant LensUniforms& lens [[buffer(0)]], texture2d<float> source [[texture(0)]],
    texture2d<float> velocities [[texture(1)]], depth2d<float> depths [[texture(2)]], texture2d<float> tiles [[texture(3)]]
) {
    float3 centre = source.sample(nearestClamp, in.uv).rgb;
    float2 streak = tiles.sample(linearClamp, in.uv, level(0)).xy * lens.shutter;
    float size = length(streak);
    if (size < 0.75) { return float4(centre, 1.0); }
    streak *= min(1.0, lens.maxStreak / size);
    size = min(size, lens.maxStreak);
    float own = length(velocities.sample(nearestClamp, in.uv).xy * lens.resolution) * lens.shutter;
    float z = linearDepth(depths.sample(nearestClamp, in.uv), lens.nearPlane);
    float noise = interleavedNoise(in.position.xy, lens.frameIndex) - 0.5;
    const int taps = 13;
    float total = 1.0 / max(own, 0.5);
    float3 sum = centre * total;
    for (int i = 0; i < taps; ++i) {
        float t = (float(i) + 0.5 + noise) / float(taps) - 0.5;
        float2 uv = in.uv + streak * t * lens.texel;
        float distance = abs(t) * size;
        float zs = linearDepth(depths.sample(nearestClamp, uv), lens.nearPlane);
        float speed = length(velocities.sample(nearestClamp, uv).xy * lens.resolution) * lens.shutter;
        float inFront = saturate(1.0 - (zs - z) / (0.06 * z)), behind = saturate(1.0 - (z - zs) / (0.06 * z));
        float w = inFront * saturate(1.0 - distance / max(speed * 0.5, 0.01) + 0.5) + behind * saturate(1.0 - distance / max(own * 0.5, 0.01) + 0.5);
        w += 2.0 * (1.0 - smoothstep(0.95 * speed * 0.5, 1.05 * speed * 0.5 + 0.01, distance)) * (1.0 - smoothstep(0.95 * own * 0.5, 1.05 * own * 0.5 + 0.01, distance));
        w /= max(speed, 0.5);
        sum += source.sample(linearClamp, uv, level(0)).rgb * w;
        total += w;
    }
    return float4(sum / total, 1.0);
}

// MARK: Bloom

fragment float4 bloomDownFragment(FullScreen in [[stage_in]], constant float& first [[buffer(0)]], texture2d<float> source [[texture(0)]]) {
    float2 t = 1.0 / float2(source.get_width(), source.get_height());
    float2 at[13] = { float2(-2, -2), float2(0, -2), float2(2, -2), float2(-2, 0), float2(0, 0), float2(2, 0), float2(-2, 2), float2(0, 2),
                      float2(2, 2), float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    float weight[13] = { 0.03125, 0.0625, 0.03125, 0.0625, 0.125, 0.0625, 0.03125, 0.0625, 0.03125, 0.125, 0.125, 0.125, 0.125 };
    float3 sum = 0.0;
    float total = 0.0;
    for (int i = 0; i < 13; ++i) {
        float3 c = min(source.sample(linearClamp, in.uv + at[i] * t, level(0)).rgb, 2000.0);
        float w = weight[i] * (first > 0.0 ? 1.0 / (1.0 + luminance(c) * 0.05) : 1.0);
        sum += c * w;
        total += w;
    }
    return float4(sum / total, 1.0);
}

fragment float4 bloomUpFragment(FullScreen in [[stage_in]], constant float& spread [[buffer(0)]], texture2d<float> source [[texture(0)]]) {
    float2 t = spread / float2(source.get_width(), source.get_height());
    float3 c = source.sample(linearClamp, in.uv, level(0)).rgb * 4.0;
    c += (source.sample(linearClamp, in.uv + float2(t.x, 0), level(0)).rgb + source.sample(linearClamp, in.uv - float2(t.x, 0), level(0)).rgb
        + source.sample(linearClamp, in.uv + float2(0, t.y), level(0)).rgb + source.sample(linearClamp, in.uv - float2(0, t.y), level(0)).rgb) * 2.0;
    c += source.sample(linearClamp, in.uv + t, level(0)).rgb + source.sample(linearClamp, in.uv - t, level(0)).rgb
        + source.sample(linearClamp, in.uv + float2(t.x, -t.y), level(0)).rgb + source.sample(linearClamp, in.uv + float2(-t.x, t.y), level(0)).rgb;
    return float4(c / 16.0, 1.0);
}

inline float3 ghostLight(texture2d<float> bright, float2 uv, float threshold) {
    return min(max(bright.sample(linearClamp, uv, level(0)).rgb - threshold, 0.0), 24.0);
}

// Horizontal streaks of anamorphic glass and the ghosts of light bouncing between elements.
fragment float4 flareFragment(FullScreen in [[stage_in]], constant FlareUniforms& flare [[buffer(0)]], texture2d<float> bright [[texture(0)]]) {
    float3 sum = 0.0;
    if (flare.streak > 0.0) {
        float3 line = 0.0;
        float total = 0.0;
        for (int i = -24; i <= 24; ++i) {
            float x = float(i) / 24.0;
            float offset = sign(x) * x * x * 0.42;
            float w = exp(-abs(x) * 3.2);
            line += min(ghostLight(bright, in.uv + float2(offset, 0.0), flare.threshold) * 2.0, 40.0) * w;
            total += w;
        }
        sum += line / total * float3(0.35, 0.62, 1.0) * flare.streak;
    }
    if (flare.ghosts > 0.0) {
        float2 mirrored = 1.0 - in.uv, axis = 0.5 - mirrored;
        float scales[5] = { 0.42, 0.78, 1.35, 1.75, 0.18 };
        float3 tints[5] = { float3(0.5, 0.75, 1.0), float3(0.6, 1.0, 0.7), float3(1.0, 0.65, 0.4), float3(0.8, 0.55, 1.0), float3(1.0, 0.85, 0.6) };
        for (int i = 0; i < 5; ++i) {
            float2 uv = mirrored + axis * scales[i];
            float2 d = abs(uv - 0.5) * 2.0;
            float fade = saturate(1.0 - max(d.x, d.y));
            sum += ghostLight(bright, uv, flare.threshold) * tints[i] * fade * 0.012 * flare.ghosts;
        }
        float2 halo = in.uv + normalize((0.5 - in.uv) * float2(flare.aspect, 1.0) + 1e-5) * float2(0.36 / flare.aspect, 0.36);
        sum += ghostLight(bright, 1.0 - halo, flare.threshold) * float3(0.9, 0.6, 0.45) * 0.006 * flare.ghosts;
    }
    return float4(sum, 1.0);
}
