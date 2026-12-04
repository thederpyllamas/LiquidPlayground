//
//  MercuryGlass.metal
//  LiquidPlayground
//
//  Engine B: Single-pass N-body Log-Sum-Exp SDF Metaball + Softmax Color Swirl +
//  2.5D Dome Normals + Snell Prismatic Dispersion + Fresnel/Gyroscope Specular.
//

#include <metal_stdlib>
#include "ShaderTypes.h"
#include "OpticalCommon.h"
using namespace metal;

struct MercuryVertexOut {
    float4 position [[position]];
    float2 uv;
};

static inline float evalMercuryField(
    float2 pixelPos,
    constant OpticalElementGPU *elements,
    int count,
    float alpha,
    texture2d_array<float, access::sample> jfaAtlas,
    float time,
    thread float *outDists,
    thread float &outMinD
) {
    float minD = 1e6;
    for (int i = 0; i < count; ++i) {
        float d = lp_evaluateElementSDF(pixelPos, elements[i], jfaAtlas, time);
        outDists[i] = d;
        minD = min(minD, d);
    }
    outMinD = minD;

    // Shifted Log-Sum-Exp smooth minimum: D(p) = m - (1/alpha) * ln(sum(exp(-alpha * (d_i - m))))
    float expSum = 0.0;
    for (int i = 0; i < count; ++i) {
        expSum += exp(-alpha * (outDists[i] - minD));
    }
    return minD - log(max(expSum, 1e-6)) / alpha;
}

static inline float evalFieldOnly(
    float2 pixelPos,
    constant OpticalElementGPU *elements,
    int count,
    float alpha,
    texture2d_array<float, access::sample> jfaAtlas,
    float time
) {
    float dists[LP_MAX_ELEMENTS];
    float minD = 1e6;
    return evalMercuryField(pixelPos, elements, count, alpha, jfaAtlas, time, dists, minD);
}

fragment float4 mercuryGlassFragment(
    MercuryVertexOut in [[stage_in]],
    texture2d<float, access::sample> backdrop [[texture(0)]],
    texture2d_array<float, access::sample> jfaAtlas [[texture(1)]],
    constant MercuryUniforms &u [[buffer(0)]],
    constant OpticalElementGPU *elements [[buffer(1)]]
) {
    float2 pixelPos = in.uv * u.resolution;
    float3 baseBg = backdrop.sample(kLinearClampSampler, in.uv).rgb;

    int count = clamp(u.elementCount, 0, LP_MAX_ELEMENTS);
    if (count == 0) {
        return float4(baseBg, 1.0);
    }

    float dists[LP_MAX_ELEMENTS];
    float minD = 1e6;
    float alpha = max(u.mergeAlpha, 0.012);
    float D = evalMercuryField(pixelPos, elements, count, alpha, jfaAtlas, u.time, dists, minD);

    // Subtle soft ambient drop shadow just outside boundary
    if (D >= 0.0) {
        float shadow = exp(-D * 0.09) * 0.24;
        return float4(baseBg * (1.0 - shadow), 1.0);
    }

    // Softmax pigment color mixing across liquid necks: w_i = exp(-beta*(d_i - m)) / sum
    float beta = max(u.swirlBeta, 0.005);
    float wSum = 0.0;
    float3 mixedRGB = float3(0.0);
    float mixedTintOpacity = 0.0;
    float avgBevelScale = 0.0;

    for (int i = 0; i < count; ++i) {
        float w = exp(-beta * (dists[i] - minD));
        wSum += w;
        mixedRGB += elements[i].color.rgb * w;
        mixedTintOpacity += elements[i].color.a * w;
        avgBevelScale += elements[i].opticalParams.y * w;
    }
    mixedRGB /= max(wSum, 1e-6);
    mixedTintOpacity /= max(wSum, 1e-6);
    avgBevelScale /= max(wSum, 1e-6);

    // 4-point central difference SDF gradient for 2.5D dome surface normal
    const float eps = 1.25;
    float dX1 = evalFieldOnly(pixelPos + float2(eps, 0.0), elements, count, alpha, jfaAtlas, u.time);
    float dX0 = evalFieldOnly(pixelPos - float2(eps, 0.0), elements, count, alpha, jfaAtlas, u.time);
    float dY1 = evalFieldOnly(pixelPos + float2(0.0, eps), elements, count, alpha, jfaAtlas, u.time);
    float dY0 = evalFieldOnly(pixelPos - float2(0.0, eps), elements, count, alpha, jfaAtlas, u.time);
    float2 grad = float2(dX1 - dX0, dY1 - dY0) / (2.0 * eps);
    float gradLen = length(grad);
    float2 n2D = (gradLen > 1e-5) ? (grad / gradLen) : float2(0.0);

    float bevelPx = max(u.bevelHeightPx * avgBevelScale, 6.0);
    float depth = clamp(-D / bevelPx, 0.0, 1.0);
    // Smooth quarter-circle / superellipse dome slope
    float domeSlope = (1.0 - depth) / max(sqrt(max(1.0 - (1.0 - depth) * (1.0 - depth), 0.04)), 0.18);
    float rimWeight = smoothstep(1.0, 0.0, depth);
    float3 N = normalize(float3(n2D * domeSlope * (0.45 + 0.95 * rimWeight), 1.0));

    // Snell's Law view ray refraction with chromatic dispersion
    float3 V = float3(0.0, 0.0, 1.0);
    float ior = clamp(u.ior, 1.05, 2.50);
    float3 refractedRay = refract(-V, N, 1.0 / ior);
    float2 texelSize = 1.0 / max(u.resolution, float2(1.0));
    float2 refractOffsetUV = refractedRay.xy * (bevelPx * 1.55) * texelSize;

    float3 refractedBg = lp_sampleBackdropDispersion(
        backdrop,
        in.uv,
        refractOffsetUV,
        u.dispersion,
        u.frostAmount,
        texelSize
    );

    // Liquid glaze tint + depth thickening
    float glazeStrength = mixedTintOpacity * (0.34 + 0.36 * (1.0 - depth * 0.4));
    float3 glassBody = mix(refractedBg, refractedBg * mix(float3(1.0), mixedRGB, 0.85) + mixedRGB * 0.22, glazeStrength);

    // Fresnel rim reflection + crisp gyroscope-reactive specular highlight
    float3 L = normalize(u.lightDir);
    float3 H = normalize(L + V);
    float cosTheta = clamp(dot(N, V), 0.0, 1.0);
    float fresnel = lp_fresnelSchlick(cosTheta, ior);
    float spec = pow(max(dot(N, H), 0.0), 72.0) * 0.95 + pow(max(dot(N, H), 0.0), 18.0) * 0.18;

    float3 rimColor = mix(float3(0.95, 0.98, 1.0), mixedRGB, 0.35);
    float3 litColor = glassBody + rimColor * fresnel * 0.72 + float3(1.0) * spec;

    // Anti-aliased outer edge against backdrop
    float aa = smoothstep(0.75, -1.25, D);
    return float4(mix(baseBg, litColor, aa), 1.0);
}
