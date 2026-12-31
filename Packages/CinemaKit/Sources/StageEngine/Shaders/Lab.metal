// From light on the sensor to a picture on the monitor: white balance, noise, clipping, log, grade, look, grain.
#include "Common.h"

inline float3 logEncode(float3 x) {
    return select((log2(max(x, 1e-10)) + 9.72) / 17.52, 10.5402377416545 * x + 0.0729055341958355, x <= 0.0078125);
}

inline float3 logDecode(float3 y) {
    return select(exp2(y * 17.52 - 9.72), (y - 0.0729055341958355) / 10.5402377416545, y <= 0.155251141552511);
}

// Film-like rendering of a wide range of light on an ordinary screen: AgX by Troy Sobotka, in the compact form
// published by Benjamin Wrensch (see THIRD_PARTY.md). Input is linear light, output is display encoded.
inline float3 printTransform(float3 color) {
    const float3x3 inset = float3x3(
        float3(0.842479062253094, 0.0423282422610123, 0.0423756549057051), float3(0.0784335999999992, 0.878468636469772, 0.0784336),
        float3(0.0792237451477643, 0.0791661274605434, 0.879142973793104));
    const float3x3 outset = float3x3(
        float3(1.19687900512017, -0.0528968517574562, -0.0529716355144438), float3(-0.0980208811401368, 1.15190312990417, -0.0980434501171241),
        float3(-0.0990297440797205, -0.0989611768448433, 1.15107367264116));
    const float low = -12.47393, high = 4.026069;
    float3 x = saturate((clamp(log2(max(inset * color, 1e-10)), low, high) - low) / (high - low));
    float3 x2 = x * x, x4 = x2 * x2;
    float3 y = 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232;
    return outset * y;
}

// Four independent numbers with the spread of a bell curve for every cell of a grid, new ones for every seed. They come
// from a sheet of noise that is laid on somewhere else each time.
constant float noiseSize = 512.0;

inline float2 noiseShift(float seed) { return floor(fract(float2(0.754877666, 0.569840291) * seed) * noiseSize); }

inline float4 gaussian(float2 cell, float seed, texture2d<float> noise) {
    return noise.sample(nearestRepeat, (cell + noiseShift(seed) + 0.5) / noiseSize, level(0));
}

inline float4 grainNoise(float2 p, float seed, texture2d<float> noise) {
    float2 cell = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return noise.sample(linearRepeat, (cell + f + noiseShift(seed) + 0.5) / noiseSize, level(0));
}

// Exposure map used on set. Stops are measured from middle grey.
inline float3 falseColor(float stops, float clipStops) {
    if (stops > clipStops - 0.12) { return float3(0.90, 0.06, 0.05); }
    if (stops > clipStops - 1.0) { return float3(0.98, 0.86, 0.10); }
    if (stops > 0.8 && stops < 1.5) { return float3(0.96, 0.62, 0.66); }
    if (stops > -0.35 && stops < 0.35) { return float3(0.22, 0.70, 0.28); }
    if (stops < -6.4) { return float3(0.36, 0.08, 0.52); }
    if (stops < -4.6) { return float3(0.08, 0.30, 0.78); }
    return float3(saturate((stops + 7.0) / 14.0));
}

struct KeyResult {
    float matte;
    float3 foreground;
};

inline KeyResult pullKey(float3 color, constant LabUniforms& lab) {
    float other = max(color.r, color.b);
    float green = (color.g - other) / max(color.g, 1e-4);
    KeyResult k;
    k.matte = 1.0 - smoothstep(lab.keyTolerance, lab.keyTolerance + max(lab.keySoftness, 0.01), green);
    k.matte = mix(1.0, k.matte, lab.keyStrength);
    float limited = min(color.g, mix(color.g, (color.r + color.b) * 0.5, lab.keySpill));
    k.foreground = float3(color.r, mix(color.g, limited, lab.keyStrength), color.b);
    return k;
}

fragment float4 labFragment(
    FullScreen in [[stage_in]], constant LabUniforms& lab [[buffer(0)]],
    texture2d<float> scene [[texture(0)]], texture2d<float> glowTight [[texture(1)]], texture2d<float> glowWide [[texture(2)]],
    texture2d<float> flare [[texture(3)]], texture2d<float> plate [[texture(4)]], texture2d<float> noise [[texture(5)]]
) {
    float2 imageUV = lab.crop.xy + in.uv * lab.crop.zw;
    float2 frameUV = (imageUV - lab.frameRect.xy) / lab.frameRect.zw;
    if (lab.squeezePreview > 1.0) {
        frameUV.x = (frameUV.x - 0.5) * lab.squeezePreview + 0.5;
        if (frameUV.x < 0.0 || frameUV.x > 1.0) { return float4(0.0, 0.0, 0.0, 1.0); }
    }
    bool outside = any(frameUV < 0.0) || any(frameUV > 1.0);
    float aspect = lab.resolution.x * lab.frameRect.z / (lab.resolution.y * lab.frameRect.w);
    float2 fromCentre = (frameUV - 0.5) * float2(aspect, 1.0) / length(float2(aspect, 1.0)) * 2.0;
    float r2 = dot(fromCentre, fromCentre);

    float bend = 1.0 + lab.distortion * (r2 - 0.6);
    float2 warped = (frameUV - 0.5) * bend + 0.5;
    float2 uv = lab.frameRect.xy + warped * lab.frameRect.zw;
    float3 color;
    if (lab.aberration > 0.0) {
        float2 shift = (frameUV - 0.5) * lab.frameRect.zw * lab.aberration * r2;
        color = float3(scene.sample(linearClamp, uv + shift, level(0)).r, scene.sample(linearClamp, uv, level(0)).g,
                       scene.sample(linearClamp, uv - shift, level(0)).b);
    } else {
        color = scene.sample(linearClamp, uv, level(0)).rgb;
    }

    float3 tight = glowTight.sample(linearClamp, uv, level(0)).rgb, wide = glowWide.sample(linearClamp, uv, level(0)).rgb;
    color = mix(color, wide, lab.bloom);
    // Light that passes through the film and bounces off its backing exposes the red layer again.
    color += float3(1.0, 0.24, 0.06) * max(luminance(tight) - 1.2, 0.0) * lab.halation;
    if (lab.diffusion > 0.0) { color = mix(color, max(color * 0.82, tight * 0.45 + wide * 0.55), lab.diffusion); }
    color += flare.sample(linearClamp, uv, level(0)).rgb;
    color *= 1.0 / square(1.0 + lab.vignette * r2 * 0.5);

    // An eye gets used to every part of what it sees: it still sees a face beside a lamp, and the wall behind it.
    if (lab.eye > 0.0) {
        float own = log2(max(luminance(color), 1e-5) / 0.18), around = log2(max(luminance(wide), 1e-5) / 0.18);
        float off = mix(own, around, 0.6), beyond = sign(off) * max(abs(off) - 1.0, 0.0);
        // From inside a room it sees the street through the window, where film is only white.
        float glare = max(off - 2.0, 0.0);
        color *= exp2(-(beyond + glare) * lab.eye);
    }

    float3x3 balance = float3x3(lab.whiteBalance[0].xyz, lab.whiteBalance[1].xyz, lab.whiteBalance[2].xyz);
    color = max(balance * color, 0.0) * lab.flicker;

    float2 photosite = floor(frameUV * float2(1920.0, 1920.0 / aspect));
    if (lab.noise > 0.0 || lab.shotNoise > 0.0) {
        float3 sigma = sqrt(lab.noise * lab.noise + lab.shotNoise * color);
        float4 n = gaussian(photosite, lab.frameIndex, noise);
        color = max(color + sigma * (n.w * 0.75 + n.rgb * 0.65), 0.0);
    }
    float3 soft = lab.clip * (1.0 - exp(-color / lab.clip));
    color = mix(min(color, lab.clip), soft, lab.lookHighlight.w);

    float matte = 1.0;
    if (lab.keyStrength > 0.0) {
        KeyResult k = pullKey(color, lab);
        matte = k.matte;
        float2 plateUV = (frameUV - 0.5) / lab.plate.w + 0.5;
        float3 behind = plate.sample(linearClamp, plateUV, level(lab.plate.y)).rgb * lab.plate.x;
        color = k.foreground * matte + behind * (1.0 - matte) + lab.plate.z * 0.02;
    }

    float3 graded;
    float glow = 1.0;
    float signal = luminance(color);
    if (lab.view == MONITOR_FALSE_COLOR) {
        graded = falseColor(log2(max(signal, 1e-6) / 0.18), log2(lab.clip / 0.18));
    } else if (lab.view == MONITOR_MATTE) {
        graded = float3(matte);
    } else if (lab.view == MONITOR_LOG) {
        graded = logEncode(color);
    } else {
        float3 c = logEncode(color * lab.balance.w);
        float pivot = 0.4135884;
        c += lab.balance.rgb;
        c = (c - pivot) * lab.contrast + pivot;
        c += lab.lift.rgb * 0.25 * (1.0 - saturate(c));
        c += lab.gain.rgb * 0.25 * saturate(c);
        float3 middle = saturate(c);
        c += lab.gamma.rgb * middle * (1.0 - middle);
        float grey = luminance(c);
        c = grey + (c - grey) * lab.saturation;

        // The look: a stock's tint, contrast and colour separation.
        float t = smoothstep(0.18, 0.68, grey);
        float3 look = c + (lab.lookShadow.rgb * (1.0 - t) + lab.lookHighlight.rgb * t);
        look = (look - pivot) * lab.lookMix.y + pivot;
        // Two strips saw red and green, and blue fell to the green one.
        float cool = look.g * 0.58 + look.b * 0.42;
        look = mix(look, float3(look.r, cool + 0.006, cool - 0.012), lab.dye.w);
        float lookGrey = luminance(look);
        float3 chroma = look - lookGrey;
        float3 axis = normalize(float3(0.72, 0.05, -0.77));
        chroma += axis * dot(chroma, axis) * lab.lookMix.z;
        look = lookGrey + chroma * lab.lookMix.x;
        c = mix(c, look, lab.lookMix.w);

        float3 light = max(logDecode(c), 0.0);
        graded = printTransform(light);
        // On a screen that can go past white, lamps and windows do. Everything up to a bright face stays as it was.
        if (lab.headroom > 1.0 && lab.view == MONITOR_GRADED) {
            float over = log2(max(luminance(light), 1e-6) / 0.18);
            glow = pow(mix(1.0, min(lab.headroom, 6.0), square(smoothstep(2.6, 7.0, over))), 1.0 / 2.2);
        }
        // A print that has lain in dye: what is white takes its colour, and black stays black.
        float3 dyed = saturate(graded) * lab.dye.rgb;
        // One colour more, put on by hand. Only a cloth is ever that red: no skin, no wood and no brick.
        float deep = color.r / max(max(color.g, color.b), 1e-4);
        dyed = mix(dyed, saturate(luminance(saturate(graded)) * 1.9) * lab.paint.rgb, lab.paint.w * smoothstep(5.4, 7.0, deep));
        graded = lab.lookShadow.w + dyed * (1.0 - lab.lookShadow.w);
        if (lab.view == MONITOR_BLACK_AND_WHITE) { graded = float3(luminance(graded)); }
    }

    if (lab.grain > 0.0 && lab.view == MONITOR_GRADED) {
        float2 p = frameUV * float2(1920.0, 1920.0 / aspect) / lab.grainSize;
        float y = luminance(graded);
        float envelope = 0.25 + 3.0 * y * (1.0 - y);
        float4 coarse = grainNoise(p, lab.frameIndex + 0.5, noise);
        float g = coarse.x * 0.7 + grainNoise(p * 1.9, lab.frameIndex + 4.5, noise).x * 0.45;
        float3 tinted = float3(g) + 0.35 * float3(coarse.y, 0.0, coarse.z);
        graded += tinted * envelope * lab.grain * 0.045;
    }

    if ((lab.tools & TOOL_PEAKING) && !outside) {
        float2 t = 1.0 / lab.resolution;
        float l = luminance(logEncode(scene.sample(linearClamp, uv, level(0)).rgb));
        float around = 0.25 * (luminance(logEncode(scene.sample(linearClamp, uv + float2(t.x, 0), level(0)).rgb)) + luminance(logEncode(scene.sample(linearClamp, uv - float2(t.x, 0), level(0)).rgb))
            + luminance(logEncode(scene.sample(linearClamp, uv + float2(0, t.y), level(0)).rgb)) + luminance(logEncode(scene.sample(linearClamp, uv - float2(0, t.y), level(0)).rgb)));
        float edge = smoothstep(0.010, 0.024, abs(l - around));
        graded = mix(graded, float3(1.0, 0.18, 0.10), edge * lab.peakingStrength);
    }
    if ((lab.tools & TOOL_ZEBRA) && !outside) {
        float stripe = step(0.5, fract((in.position.x + in.position.y + lab.frameIndex * 0.6) / 14.0));
        if (luminance(saturate(graded)) > lab.zebraLevel) { graded = mix(graded, float3(stripe), 0.65); }
    }
    graded = saturate(graded) * glow * lab.fade;
    // At full brightness the picture simply goes on past its frame.
    if (outside && lab.outsideDim < 1.0) { graded = mix(float3(luminance(graded)), graded, 0.4) * lab.outsideDim; }
    // One bit of noise hides banding in smooth gradients.
    graded += (hash12(in.position.xy + fmod(lab.frameIndex, 61.0) * 3.1) - 0.5) / 255.0;
    return float4(clamp(graded, 0.0, max(1.0, lab.headroom)), 1.0);
}
