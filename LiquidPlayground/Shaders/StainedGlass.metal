//
//  StainedGlass.metal
//  LiquidPlayground
//
//  Engine C: Multi-pass ping-pong double refraction + Beer-Lambert subtractive
//  optical absorption + inter-layer elevation shadows & tinted caustics.
//

#include <metal_stdlib>
#include "ShaderTypes.h"
#include "OpticalCommon.h"
using namespace metal;

struct StainedQuadVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex StainedQuadVertexOut stainedQuadVertex(
    uint vid [[vertex_id]],
    constant StainedQuadUniforms &u [[buffer(0)]]
) {
    float2 corners[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };
    float2 px = u.quadOriginPx + corners[vid] * u.quadSizePx;
    float2 uv = px / max(u.resolution, float2(1.0));

    // Convert top-left pixel coordinates to Metal NDC [-1, 1] (Y-up)
    float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    StainedQuadVertexOut out;
    out.position = float4(ndc, 0.0, 1.0);
    out.uv = uv;
    return out;
}

fragment float4 stainedGlassElementFragment(
    StainedQuadVertexOut in [[stage_in]],
    texture2d<float, access::sample> readTex [[texture(0)]],
    texture2d_array<float, access::sample> jfaAtlas [[texture(1)]],
    constant StainedQuadUniforms &u [[buffer(0)]]
) {
    float2 pixelPos = in.uv * u.resolution;
    float3 underColor = readTex.sample(kLinearClampSampler, in.uv).rgb;

    float d = lp_evaluateElementSDF(pixelPos, u.element, jfaAtlas, 0.0);

    // Elevation shadow & tinted caustic halo cast onto lower glass/backdrop
    if (d >= 0.0) {
        if (u.shadowCausticIntensity <= 0.005) {
            return float4(underColor, 1.0);
        }
        float2 shadowOffset = normalize(u.lightDir.xy + float2(1e-4)) * float2(-14.0, 14.0);
        float dShadow = lp_evaluateElementSDF(pixelPos - shadowOffset, u.element, jfaAtlas, 0.0);

        float shadowMask = smoothstep(26.0, -4.0, dShadow) * 0.36 * u.shadowCausticIntensity;
        float causticMask = exp(-max(dShadow, 0.0) * 0.10) * smoothstep(22.0, 0.0, dShadow) * 0.42 * u.shadowCausticIntensity;

        float3 tintedCaustic = u.element.color.rgb * causticMask * max(u.element.color.a, 0.25);
        float3 shadowed = underColor * (1.0 - shadowMask) + tintedCaustic;
        return float4(clamp(shadowed, 0.0, 1.0), 1.0);
    }

    // Central difference surface normal for single lens pane
    const float eps = 1.25;
    float dX1 = lp_evaluateElementSDF(pixelPos + float2(eps, 0.0), u.element, jfaAtlas, 0.0);
    float dX0 = lp_evaluateElementSDF(pixelPos - float2(eps, 0.0), u.element, jfaAtlas, 0.0);
    float dY1 = lp_evaluateElementSDF(pixelPos + float2(0.0, eps), u.element, jfaAtlas, 0.0);
    float dY0 = lp_evaluateElementSDF(pixelPos - float2(0.0, eps), u.element, jfaAtlas, 0.0);
    float2 grad = float2(dX1 - dX0, dY1 - dY0) / (2.0 * eps);
    float gLen = length(grad);
    float2 n2D = (gLen > 1e-5) ? (grad / gLen) : float2(0.0);

    float bevelPx = max(u.bevelHeightPx * u.element.opticalParams.y, 5.0);
    float depth = clamp(-d / bevelPx, 0.0, 1.0);
    float domeSlope = (1.0 - depth) / max(sqrt(max(1.0 - (1.0 - depth) * (1.0 - depth), 0.04)), 0.18);
    float3 N = normalize(float3(n2D * domeSlope * 1.15, 1.0));

    // Double refraction sampling from lower ping-pong texture
    float3 V = float3(0.0, 0.0, 1.0);
    float ior = clamp(u.ior, 1.05, 2.50);
    float3 refractedRay = refract(-V, N, 1.0 / ior);
    float2 texelSize = 1.0 / max(u.resolution, float2(1.0));
    float2 refractOffsetUV = refractedRay.xy * (bevelPx * 1.75) * texelSize;

    float3 refractedUnder = lp_sampleBackdropDispersion(
        readTex,
        in.uv,
        refractOffsetUV,
        u.dispersion,
        0.0,
        texelSize
    );

    // Physical Beer-Lambert subtractive optical absorption: I_out = I_in * exp(-sigma * d_glass)
    float3 tint = clamp(u.element.color.rgb, float3(0.03), float3(1.0));
    float density = u.opticalDensity * u.element.opticalParams.z * clamp(u.element.color.a, 0.05, 1.0);
    float3 sigma = -log(tint) * density;
    float localThickness = 0.65 + 0.55 * sqrt(depth);
    float3 transmitted = refractedUnder * exp(-sigma * localThickness);

    // Subtle colored stained-glass bevel scatter + crisp top-surface specular & Fresnel
    float3 L = normalize(u.lightDir);
    float3 H = normalize(L + V);
    float fresnel = lp_fresnelSchlick(clamp(dot(N, V), 0.0, 1.0), ior);
    float spec = pow(max(dot(N, H), 0.0), 86.0) * 1.05 + pow(max(dot(N, H), 0.0), 20.0) * 0.14;

    float rimGlow = (1.0 - depth) * 0.22 * u.element.color.a;
    float3 glassPixel = transmitted + u.element.color.rgb * rimGlow + float3(0.96, 0.98, 1.0) * fresnel * 0.58 + float3(1.0) * spec;

    float aa = smoothstep(0.75, -1.25, d);
    return float4(mix(underColor, glassPixel, aa), 1.0);
}
