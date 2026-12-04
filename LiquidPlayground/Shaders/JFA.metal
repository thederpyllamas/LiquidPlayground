//
//  JFA.metal
//  LiquidPlayground
//
//  Jump Flooding Algorithm (JFA) compute kernels for baking freehand closed paths
//  into compact 2D signed distance textures (R16Float).
//

#include <metal_stdlib>
#include "ShaderTypes.h"
using namespace metal;

static inline float distPointToSegment(float2 p, float2 a, float2 b, thread float2 &closest) {
    float2 pa = p - a;
    float2 ba = b - a;
    float denom = max(dot(ba, ba), 1e-8);
    float h = clamp(dot(pa, ba) / denom, 0.0, 1.0);
    closest = a + ba * h;
    return length(p - closest);
}

/// Pass 1: Seed nearest-boundary pixel coordinates and compute even-odd inside/outside mask.
kernel void jfaSeedKernel(
    constant float2 *polyPoints      [[buffer(0)]],
    constant JFAUniforms &u          [[buffer(1)]],
    texture2d<float, access::write> seedTex [[texture(0)]],
    texture2d<float, access::write> signTex [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= uint(u.textureSize) || gid.y >= uint(u.textureSize)) return;

    float N = float(u.textureSize);
    float2 uv = (float2(gid) + 0.5) / N; // [0, 1]

    float bestDist = 1e6;
    float2 bestClosest = float2(-1.0);
    bool inside = false;

    int count = clamp(u.pointCount, 3, LP_MAX_POLY_POINTS);
    for (int i = 0; i < count; ++i) {
        int j = (i + 1) % count;
        float2 a = polyPoints[i] + 0.5; // Convert from [-0.5, 0.5] to [0, 1]
        float2 b = polyPoints[j] + 0.5;

        // Even-odd raycast test for inside/outside sign
        bool cond = ((a.y > uv.y) != (b.y > uv.y));
        if (cond) {
            float intersectX = (b.x - a.x) * (uv.y - a.y) / ((b.y - a.y) + 1e-7) + a.x;
            if (uv.x < intersectX) {
                inside = !inside;
            }
        }

        float2 closest;
        float d = distPointToSegment(uv, a, b, closest);
        if (d < bestDist) {
            bestDist = d;
            bestClosest = closest;
        }
    }

    // Seed pixels within 1.5 texels of the boundary with exact sub-texel closest point
    float texelDist = bestDist * N;
    if (texelDist <= 1.75) {
        seedTex.write(float4(bestClosest * N, 1.0, 1.0), gid);
    } else {
        seedTex.write(float4(-1.0, -1.0, 0.0, 1.0), gid);
    }
    signTex.write(float4(inside ? -1.0 : 1.0, 0.0, 0.0, 1.0), gid);
}

/// Pass 2: Iterative Jump Flooding step with step size `u.jumpStep`.
kernel void jfaStepKernel(
    constant JFAUniforms &u                 [[buffer(0)]],
    texture2d<float, access::read>  inSeed  [[texture(0)]],
    texture2d<float, access::write> outSeed [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int N = u.textureSize;
    if (int(gid.x) >= N || int(gid.y) >= N) return;

    float2 p = float2(gid) + 0.5;
    float4 best = inSeed.read(gid);
    float bestDistSq = (best.x >= 0.0) ? dot(best.xy - p, best.xy - p) : 1e12;

    int step = max(u.jumpStep, 1);
    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            int2 coord = int2(gid) + int2(dx * step, dy * step);
            if (coord.x < 0 || coord.y < 0 || coord.x >= N || coord.y >= N) continue;
            float4 candidate = inSeed.read(uint2(coord));
            if (candidate.x >= 0.0) {
                float2 diff = candidate.xy - p;
                float dSq = dot(diff, diff);
                if (dSq < bestDistSq) {
                    bestDistSq = dSq;
                    best = candidate;
                }
            }
        }
    }

    outSeed.write(best, gid);
}

/// Pass 3: Convert nearest boundary coordinate + winding sign into signed distance in normalized [0, 1] units.
kernel void jfaFinalizeKernel(
    constant JFAUniforms &u                       [[buffer(0)]],
    texture2d<float, access::read> seedTex        [[texture(0)]],
    texture2d<float, access::read> signTex        [[texture(1)]],
    texture2d_array<float, access::write> sdfAtlas [[texture(2)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int N = u.textureSize;
    if (int(gid.x) >= N || int(gid.y) >= N) return;

    float2 p = float2(gid) + 0.5;
    float4 nearest = seedTex.read(gid);
    float signVal = signTex.read(gid).r; // -1 inside, +1 outside

    float distNorm = 1.0;
    if (nearest.x >= 0.0) {
        distNorm = length(nearest.xy - p) / float(N);
    }

    float signedDist = distNorm * signVal;
    sdfAtlas.write(float4(signedDist, 0.0, 0.0, 1.0), gid, uint(max(0, u.slotIndex)));
}
