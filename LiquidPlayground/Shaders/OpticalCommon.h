//
//  OpticalCommon.h
//  LiquidPlayground
//
//  Shared Metal SDF & Optical Helper Functions
//

#ifndef OpticalCommon_h
#define OpticalCommon_h

#ifdef __METAL_VERSION__
#include <metal_stdlib>
#include "ShaderTypes.h"
using namespace metal;

constant constexpr sampler kLinearClampSampler(
    coord::normalized,
    address::clamp_to_edge,
    filter::linear
);

static inline float2 lp_rotate2D(float2 p, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    return float2(c * p.x + s * p.y, -s * p.x + c * p.y);
}

static inline float lp_sdCircle(float2 p, float r) {
    return length(p) - r;
}

static inline float lp_sdRoundedBox(float2 p, float2 b, float r) {
    float rr = min(r, min(b.x, b.y));
    float2 q = abs(p) - b + rr;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rr;
}

static inline float lp_sdCapsule(float2 p, float2 halfSize) {
    float r = min(halfSize.x, halfSize.y);
    if (halfSize.x >= halfSize.y) {
        float seg = max(0.0, halfSize.x - r);
        float2 q = float2(p.x - clamp(p.x, -seg, seg), p.y);
        return length(q) - r;
    } else {
        float seg = max(0.0, halfSize.y - r);
        float2 q = float2(p.x, p.y - clamp(p.y, -seg, seg));
        return length(q) - r;
    }
}

static inline float lp_sdSquircle(float2 p, float2 halfSize) {
    float2 hs = max(halfSize, float2(1.0));
    float2 q = abs(p) / hs;
    float n = 4.2;
    float val = pow(pow(q.x, n) + pow(q.y, n), 1.0 / n);
    float scale = min(hs.x, hs.y);
    return (val - 1.0) * scale;
}

static inline float lp_mod(float x, float y) {
    return x - y * floor(x / y);
}

static inline float lp_sdRegularPolygon(float2 p, float r, int n) {
    int sides = clamp(n, 3, 12);
    float fn = float(sides);
    float an = M_PI_F / fn;
    float2 acs = float2(cos(an), sin(an));
    float bn = lp_mod(atan2(p.x, -p.y) + M_PI_F, 2.0 * an) - an;
    float2 q = length(p) * float2(cos(bn), abs(sin(bn)));
    q -= r * acs;
    q.y += clamp(-q.y, 0.0, r * acs.y);
    return length(q) * sign(q.x);
}

static inline float lp_sdStar(float2 p, float r, int nPoints, float innerRatio) {
    int n = clamp(nPoints, 3, 16);
    float fn = float(n);
    float m = clamp(innerRatio, 0.18, 0.90);
    float an = M_PI_F / fn;
    float en = M_PI_F / (m * (fn - 2.0) + 2.0);
    float2 acs = float2(cos(an), sin(an));
    float2 ecs = float2(cos(en), sin(en));

    float bn = lp_mod(atan2(p.x, -p.y) + 2.0 * M_PI_F, 2.0 * an) - an;
    float2 q = length(p) * float2(cos(bn), abs(sin(bn)));
    q -= r * acs;
    q += ecs * clamp(-dot(q, ecs), 0.0, r * acs.y / max(ecs.y, 0.001));
    return length(q) * sign(q.x);
}

static inline float lp_sdRing(float2 p, float outerR, float thicknessRatio) {
    float thick = clamp(thicknessRatio, 0.10, 0.75) * outerR;
    float midR = outerR - 0.5 * thick;
    return abs(length(p) - midR) - 0.5 * thick;
}

static inline float lp_sdHeart(float2 p, float r) {
    float scale = max(r, 1.0) * 1.12;
    float2 q = float2(abs(p.x) / scale, (-p.y + scale * 0.48) / scale);
    if (q.y + q.x > 1.0) {
        return (sqrt(dot(q - float2(0.25, 0.75), q - float2(0.25, 0.75))) - 0.25 * sqrt(2.0)) * scale;
    }
    float d1 = dot(q - float2(0.0, 1.0), q - float2(0.0, 1.0));
    float t = 0.5 * max(q.x + q.y, 0.0);
    float d2 = dot(q - float2(t, t), q - float2(t, t));
    return sqrt(min(d1, d2)) * sign(q.x - q.y) * scale;
}

static inline float lp_sdOrganicBlob(float2 p, float r, float lobes, float waviness, float time) {
    float angle = atan2(p.y, p.x);
    float k = clamp(lobes, 3.0, 9.0);
    float wave = sin(k * angle + time * 0.45) * 0.65 + cos((k - 1.0) * angle - time * 0.35) * 0.35;
    float effR = r * (0.86 + clamp(waviness, 0.04, 0.38) * 0.45 * wave);
    return length(p) - effR;
}

static inline float lp_evaluateElementSDF(
    float2 pixelPos,
    constant OpticalElementGPU &el,
    texture2d_array<float, access::sample> jfaAtlas,
    float time
) {
    float2 local = lp_rotate2D(pixelPos - el.centerPx, el.opticalParams.x);
    float2 hs = max(el.halfSizePx, float2(2.0));
    float minHalf = min(hs.x, hs.y);

    switch (el.shapeType) {
        case LP_SHAPE_CIRCLE:
            return lp_sdCircle(local, minHalf);
        case LP_SHAPE_CAPSULE:
            return lp_sdCapsule(local, hs);
        case LP_SHAPE_ROUNDED_RECT:
            return lp_sdRoundedBox(local, hs, el.shapeParams.x);
        case LP_SHAPE_SQUIRCLE:
            return lp_sdSquircle(local, hs);
        case LP_SHAPE_POLYGON:
            return lp_sdRegularPolygon(local, minHalf, int(el.shapeParams.y + 0.5));
        case LP_SHAPE_STAR:
            return lp_sdStar(local, minHalf, int(el.shapeParams.y + 0.5), el.shapeParams.z);
        case LP_SHAPE_RING:
            return lp_sdRing(local, minHalf, el.shapeParams.z);
        case LP_SHAPE_HEART:
            return lp_sdHeart(local, minHalf);
        case LP_SHAPE_ORGANIC_BLOB:
            return lp_sdOrganicBlob(local, minHalf, el.shapeParams.w, el.opticalParams.w, time);
        case LP_SHAPE_CUSTOM_JFA: {
            if (el.jfaSlot >= 0 && el.jfaSlot < LP_MAX_JFA_SLOTS) {
                // Normalized coordinates inside [-1, 1] bounding box of shape
                float2 boxNorm = local / hs;
                float2 uv = boxNorm * 0.5 + 0.5;
                float2 clampedUV = clamp(uv, float2(0.002), float2(0.998));
                float dNorm = jfaAtlas.sample(kLinearClampSampler, clampedUV, el.jfaSlot).r;
                float outsideDist = length(max(abs(local) - hs, 0.0));
                float scalePx = max(hs.x, hs.y) * 2.0;
                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
                    return max(dNorm * scalePx, outsideDist);
                }
                return dNorm * scalePx;
            }
            return lp_sdCircle(local, minHalf);
        }
        default:
            return lp_sdCircle(local, minHalf);
    }
}

static inline float3 lp_sampleBackdropDispersion(
    texture2d<float, access::sample> backdrop,
    float2 baseUV,
    float2 refractOffsetUV,
    float dispersion,
    float frostAmount,
    float2 texelSize
) {
    float dispScale = dispersion * 0.38;
    float2 uvR = clamp(baseUV + refractOffsetUV * (1.0 - dispScale), float2(0.001), float2(0.999));
    float2 uvG = clamp(baseUV + refractOffsetUV, float2(0.001), float2(0.999));
    float2 uvB = clamp(baseUV + refractOffsetUV * (1.0 + dispScale), float2(0.001), float2(0.999));

    if (frostAmount <= 0.005) {
        float r = backdrop.sample(kLinearClampSampler, uvR).r;
        float g = backdrop.sample(kLinearClampSampler, uvG).g;
        float b = backdrop.sample(kLinearClampSampler, uvB).b;
        return float3(r, g, b);
    }

    // 5-tap Poisson/diamond frost blur per channel for 60fps A14 budget
    float blurPx = frostAmount * 14.0;
    float2 stepUV = texelSize * blurPx;
    float2 offsets[5] = {
        float2(0.0, 0.0),
        float2(0.86, 0.5),
        float2(-0.86, 0.5),
        float2(0.5, -0.86),
        float2(-0.5, -0.86)
    };
    float3 sum = float3(0.0);
    for (int i = 0; i < 5; ++i) {
        float2 o = offsets[i] * stepUV;
        float r = backdrop.sample(kLinearClampSampler, clamp(uvR + o, float2(0.001), float2(0.999))).r;
        float g = backdrop.sample(kLinearClampSampler, clamp(uvG + o, float2(0.001), float2(0.999))).g;
        float b = backdrop.sample(kLinearClampSampler, clamp(uvB + o, float2(0.001), float2(0.999))).b;
        sum += float3(r, g, b);
    }
    return sum * 0.2;
}

static inline float lp_fresnelSchlick(float cosTheta, float ior) {
    float f0 = pow((1.0 - ior) / (1.0 + ior), 2.0);
    f0 = max(f0, 0.04);
    return f0 + (1.0 - f0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 4.0);
}

#endif // __METAL_VERSION__
#endif /* OpticalCommon_h */
