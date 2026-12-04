//
//  PatternShaders.metal
//  LiquidPlayground
//
//  11 procedural Metal geometric pattern generators + image finishing shader.
//

#include <metal_stdlib>
#include "ShaderTypes.h"
using namespace metal;

struct FullscreenVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex FullscreenVertexOut fullscreenQuadVertex(uint vid [[vertex_id]]) {
    float2 positions[4] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2( 1.0,  1.0)
    };
    float2 uvs[4] = {
        float2(0.0, 1.0),
        float2(1.0, 1.0),
        float2(0.0, 0.0),
        float2(1.0, 0.0)
    };
    FullscreenVertexOut out;
    out.position = float4(positions[vid], 0.0, 1.0);
    out.uv = uvs[vid];
    return out;
}

static inline float2 rotateVec(float2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

static inline float2 mod2(float2 x, float2 y) {
    return x - y * floor(x / y);
}

static inline float mod1(float x, float y) {
    return x - y * floor(x / y);
}

static inline float hash21(float2 p, uint seed) {
    float3 p3 = fract(float3(p.xyx) * 0.1031 + float(seed & 1023u) * 0.0017);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float2 hash22(float2 p, uint seed) {
    float3 p3 = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973) + float(seed & 1023u) * 0.0013);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

static inline float3 rgb2hsv(float3 c) {
    float4 K = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 p = mix(float4(c.bg, K.wz), float4(c.gb, K.xy), step(c.b, c.g));
    float4 q = mix(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    float e = 1.0e-10;
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

static inline float3 hsv2rgb(float3 c) {
    float4 K = float4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    float3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

static inline float3 samplePalette(constant PatternUniforms &u, float t, float hueShift) {
    int count = clamp(u.paletteCount, 2, LP_MAX_PALETTE);
    float ft = fract(t) * float(count);
    int i0 = int(floor(ft)) % count;
    int i1 = (i0 + 1) % count;
    float frac = smoothstep(0.0, 1.0, fract(ft));
    float3 col = mix(u.palette[i0].rgb, u.palette[i1].rgb, frac);
    if (abs(hueShift) > 0.001) {
        float3 hsv = rgb2hsv(col);
        hsv.x = fract(hsv.x + hueShift);
        col = hsv2rgb(hsv);
    }
    return col;
}

static inline float3 applyColorGrading(float3 col, float brightness, float contrast, float saturation) {
    col *= brightness;
    col = (col - 0.5) * contrast + 0.5;
    float luma = dot(col, float3(0.2126, 0.7152, 0.0722));
    col = mix(float3(luma), col, saturation);
    return clamp(col, 0.0, 1.0);
}

fragment float4 patternBackdropFragment(
    FullscreenVertexOut in [[stage_in]],
    constant PatternUniforms &u [[buffer(0)]]
) {
    float minDim = max(min(u.resolution.x, u.resolution.y), 1.0);
    float2 centered = (in.uv * u.resolution - 0.5 * u.resolution) / minDim;

    float t = u.time * u.speed;
    float hueShift = (u.motionStyle == 4) ? fract(t * 0.08) : 0.0;

    // Motion style transforms
    float2 flowDir = float2(cos(u.flowAngleRad), sin(u.flowAngleRad));
    float2 p = centered;
    if (u.motionStyle == 0) { // linearScroll
        p += flowDir * t * 0.18;
    } else if (u.motionStyle == 1) { // orbit
        p += float2(cos(t * 0.65), sin(t * 0.65)) * 0.18;
    } else if (u.motionStyle == 2) { // breathe
        p *= (1.0 + 0.14 * sin(t * 1.15));
    } else if (u.motionStyle == 3) { // rotate
        p = rotateVec(p, t * 0.25);
    }

    p = rotateVec(p, u.rotationRad);

    // Optional touch-reactive ripple distortion
    if (u.touchRippleEnabled != 0 && u.rippleAge >= 0.0 && u.rippleAge < 2.5) {
        float2 rippleCenter = (u.rippleOrigin * u.resolution - 0.5 * u.resolution) / minDim;
        float dRip = length(centered - rippleCenter);
        float waveRadius = u.rippleAge * 0.75;
        float envelope = exp(-abs(dRip - waveRadius) * 14.0) * exp(-u.rippleAge * 1.4);
        float2 dirRip = (dRip > 1e-4) ? ((centered - rippleCenter) / dRip) : float2(0.0);
        p += dirRip * sin((dRip - waveRadius) * 42.0) * 0.024 * envelope;
    }

    float scale = clamp(u.tileScale, 0.25, 4.0) * 6.5;
    float2 gp = p * scale;
    float stroke = clamp(u.strokeWidth, 0.015, 0.85);
    float softness = clamp(u.cornerSoftness, 0.0, 1.0) * 0.18 + 0.012;
    float3 bgCol = (u.pureBlackOLED != 0) ? float3(0.0) : samplePalette(u, 0.0, hueShift) * 0.16;
    float3 col = bgCol;

    switch (u.generatorIndex) {
        case 0: { // 1. Refraction Grid & Checkerboard
            float2 cell = floor(gp);
            float2 f = fract(gp) - 0.5;
            float checker = fmod(abs(cell.x + cell.y), 2.0);
            float gridLine = min(abs(f.x), abs(f.y));
            float lineMask = 1.0 - smoothstep(stroke * 0.25, stroke * 0.25 + softness, gridLine);
            float3 cA = (u.pureBlackOLED != 0) ? float3(0.0) : samplePalette(u, 0.15, hueShift) * 0.25;
            float3 cB = samplePalette(u, 0.55 + checker * 0.25, hueShift);
            col = mix(cA, cB * 0.42, checker);
            float3 lineCol = samplePalette(u, 0.85, hueShift);
            col = mix(col, lineCol, lineMask);
            break;
        }
        case 1: { // 2. Micro-Dot Matrix
            float2 cell = floor(gp);
            float2 f = fract(gp) - 0.5;
            float r = mix(0.12, 0.46, u.density);
            float d = length(f) - r;
            float mask = 1.0 - smoothstep(-softness, softness, d);
            float idx = hash21(cell, u.seed);
            float3 dotCol = samplePalette(u, idx, hueShift);
            col = mix(bgCol, dotCol, mask);
            break;
        }
        case 2: { // 3. Wave Stripes
            float wave = sin(gp.y * u.warpFrequency + t * 0.7) * u.warpAmplitude * 1.4;
            float band = fract(gp.x + wave);
            float dist = abs(band - 0.5);
            float mask = 1.0 - smoothstep(stroke * 0.45, stroke * 0.45 + softness, dist);
            float3 stripeCol = samplePalette(u, floor(gp.x + wave) * 0.17, hueShift);
            col = mix(bgCol, stripeCol, mask);
            break;
        }
        case 3: { // 4. Concentric Ripples / Bullseye
            float2 c1 = float2(0.28 * cos(t * 0.4), 0.28 * sin(t * 0.4)) * u.warpAmplitude;
            float2 c2 = -c1;
            float d1 = length(p - c1) * scale * 1.1;
            float d2 = length(p - c2) * scale * 1.1;
            float rings = sin(d1 * 3.14159 - t) * 0.5 + sin(d2 * 3.14159 + t * 0.6) * 0.5 * u.density;
            float mask = smoothstep(-stroke, stroke + softness, abs(rings) - (1.0 - stroke));
            float3 ringCol = samplePalette(u, rings * 0.5 + 0.5, hueShift);
            col = mix(bgCol, ringCol, 1.0 - mask);
            break;
        }
        case 4: { // 5. Hexagonal Honeycomb
            const float2 s = float2(1.0, 1.7320508);
            float2 h = s * 0.5;
            float2 a = mod2(gp, s) - h;
            float2 b = mod2(gp - h, s) - h;
            float2 gv = (dot(a, a) < dot(b, b)) ? a : b;
            float2 id = gp - gv;
            float hexDist = max(abs(gv.x), dot(abs(gv), normalize(s)));
            float edge = abs(0.5 - hexDist);
            float borderMask = 1.0 - smoothstep(stroke * 0.22, stroke * 0.22 + softness, edge);
            float fillTone = hash21(round(id * 2.0), u.seed);
            float3 fillCol = (u.pureBlackOLED != 0) ? float3(0.0) : samplePalette(u, fillTone, hueShift) * 0.25;
            float3 edgeCol = samplePalette(u, fillTone + 0.35, hueShift);
            col = mix(fillCol, edgeCol, borderMask);
            break;
        }
        case 5: { // 6. Isometric Tumbling Blocks
            float2 iso = gp * 0.85;
            const float2 r = float2(1.0, 1.7320508);
            float2 h = r * 0.5;
            float2 a = mod2(iso, r) - h;
            float2 b = mod2(iso - h, r) - h;
            float2 gv = (dot(a, a) < dot(b, b)) ? a : b;
            float ang = atan2(gv.y, gv.x);
            int face = (ang > 0.5236 && ang < 2.618) ? 0 : ((ang <= 0.5236 && ang > -1.5708) ? 1 : 2);
            float3 c0 = samplePalette(u, 0.12, hueShift);
            float3 c1 = samplePalette(u, 0.45, hueShift) * 0.68;
            float3 c2 = (u.pureBlackOLED != 0) ? float3(0.03) : samplePalette(u, 0.80, hueShift) * 0.35;
            col = (face == 0) ? c0 : ((face == 1) ? c1 : c2);
            float edge = abs(max(abs(gv.x), dot(abs(gv), normalize(r))) - 0.5);
            float line = 1.0 - smoothstep(stroke * 0.14, stroke * 0.14 + softness, edge);
            col = mix(col, bgCol, line * 0.65);
            break;
        }
        case 6: { // 7. Truchet Curved Tiles
            float2 cell = floor(gp);
            float2 f = fract(gp) - 0.5;
            if (hash21(cell, u.seed) > 0.5) f.x = -f.x;
            float d1 = length(f - float2(0.5)) - 0.5;
            float d2 = length(f + float2(0.5)) - 0.5;
            float d = min(abs(d1), abs(d2));
            float mask = 1.0 - smoothstep(stroke * 0.28, stroke * 0.28 + softness, d);
            float3 arcCol = samplePalette(u, (cell.x + cell.y) * 0.12 + d * 0.4, hueShift);
            col = mix(bgCol, arcCol, mask);
            break;
        }
        case 7: { // 8. Voronoi / Cellular Mosaic
            float2 n = floor(gp);
            float2 f = fract(gp);
            float md = 8.0;
            float md2 = 8.0;
            float2 bestCell = float2(0.0);
            for (int j = -1; j <= 1; ++j) {
                for (int i = -1; i <= 1; ++i) {
                    float2 g = float2(float(i), float(j));
                    float2 o = hash22(n + g, u.seed);
                    o = 0.5 + 0.42 * sin(t * 0.55 + 6.2831 * o);
                    float2 rVec = g + o - f;
                    float d = dot(rVec, rVec);
                    if (d < md) {
                        md2 = md;
                        md = d;
                        bestCell = n + g;
                    } else if (d < md2) {
                        md2 = d;
                    }
                }
            }
            float edgeDist = sqrt(md2) - sqrt(md);
            float edgeMask = 1.0 - smoothstep(stroke * 0.20, stroke * 0.20 + softness, edgeDist);
            float cellTone = hash21(bestCell, u.seed);
            float3 cellCol = (u.pureBlackOLED != 0) ? float3(0.0) : samplePalette(u, cellTone, hueShift) * 0.45;
            float3 borderCol = samplePalette(u, cellTone + 0.5, hueShift);
            col = mix(cellCol, borderCol, edgeMask);
            break;
        }
        case 8: { // 9. Spirograph / Hypotrochoid Mandala
            float r = length(p) * scale * 0.32;
            float a = atan2(p.y, p.x);
            float fold = float(clamp(u.symmetryFold, 3, 16));
            float fa = mod1(a + M_PI_F, (2.0 * M_PI_F) / fold) - M_PI_F / fold;
            float curve = abs(sin(r * u.warpFrequency * 3.14 - t * 0.4) - cos(fa * fold * 0.5) * (0.4 + u.warpAmplitude));
            float mask = 1.0 - smoothstep(stroke * 0.35, stroke * 0.35 + softness, curve);
            float3 mandCol = samplePalette(u, r * 0.35 + abs(fa), hueShift);
            col = mix(bgCol, mandCol, mask);
            break;
        }
        case 9: { // 10. Optical Moiré Sunburst
            float r = length(p) * scale * 1.4;
            float a = atan2(p.y, p.x);
            float rays = sin(a * float(clamp(u.symmetryFold, 3, 16) * 2) + t * 0.5);
            float rings = sin(r * (2.5 + u.density * 4.0) - t * 0.8);
            float interference = rays * rings;
            float mask = smoothstep(-stroke * 0.5, stroke * 0.5 + softness, interference);
            float3 c1 = (u.pureBlackOLED != 0) ? float3(0.0) : samplePalette(u, 0.1, hueShift) * 0.18;
            float3 c2 = samplePalette(u, r * 0.08 + a / (2.0 * M_PI_F), hueShift);
            col = mix(c1, c2, mask);
            break;
        }
        default: { // 11. Multi-Point Animated Mesh Gradient
            float3 acc = float3(0.0);
            float wSum = 0.0;
            int pts = clamp(u.paletteCount, 2, LP_MAX_PALETTE);
            for (int i = 0; i < pts; ++i) {
                float fi = float(i);
                float2 anchor = float2(
                    0.42 * cos(t * (0.28 + 0.07 * fi) + fi * 1.7),
                    0.42 * sin(t * (0.23 + 0.06 * fi) + fi * 2.3)
                );
                float d = length(p - anchor);
                float w = exp(-d * (2.2 + u.density * 2.4));
                acc += samplePalette(u, fi / float(pts), hueShift) * w;
                wSum += w;
            }
            col = acc / max(wSum, 1e-4);
            if (u.pureBlackOLED != 0) {
                float edgeVig = smoothstep(0.95, 0.15, length(p));
                col *= edgeVig;
            }
            break;
        }
    }

    col = applyColorGrading(col, u.brightness, u.contrast, u.saturation);
    return float4(col, 1.0);
}

/// Blit / Finishing shader for custom cropped photo backdrops.
fragment float4 imageBackdropFinishFragment(
    FullscreenVertexOut in [[stage_in]],
    texture2d<float, access::sample> sourcePhoto [[texture(0)]],
    constant ImageFinishUniforms &u [[buffer(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);

    // Aspect-fill UV mapping so rotation never stretches
    float targetAspect = u.resolution.x / max(u.resolution.y, 1.0);
    float srcAspect = u.sourceSize.x / max(u.sourceSize.y, 1.0);
    float2 uv = in.uv;
    if (srcAspect > targetAspect) {
        float scaleX = targetAspect / srcAspect;
        uv.x = (uv.x - 0.5) * scaleX + 0.5;
    } else {
        float scaleY = srcAspect / targetAspect;
        uv.y = (uv.y - 0.5) * scaleY + 0.5;
    }

    float3 col;
    if (u.blurAmount <= 0.01) {
        col = sourcePhoto.sample(s, clamp(uv, float2(0.001), float2(0.999))).rgb;
    } else {
        float2 texel = (1.0 / max(u.sourceSize, float2(1.0))) * (u.blurAmount * 22.0);
        float2 offs[9] = {
            float2(0.0, 0.0),
            float2(1.0, 0.0), float2(-1.0, 0.0),
            float2(0.0, 1.0), float2(0.0, -1.0),
            float2(0.707, 0.707), float2(-0.707, 0.707),
            float2(0.707, -0.707), float2(-0.707, -0.707)
        };
        float3 sum = float3(0.0);
        for (int i = 0; i < 9; ++i) {
            sum += sourcePhoto.sample(s, clamp(uv + offs[i] * texel, float2(0.001), float2(0.999))).rgb;
        }
        col = sum / 9.0;
    }

    col += u.brightness;
    col = (col - 0.5) * u.contrast + 0.5;
    float luma = dot(col, float3(0.2126, 0.7152, 0.0722));
    col = mix(float3(luma), col, u.saturation);
    return float4(clamp(col, 0.0, 1.0), 1.0);
}

/// Simple full-screen texture blit used by Native mode MTKView.
fragment float4 passthroughBlitFragment(
    FullscreenVertexOut in [[stage_in]],
    texture2d<float, access::sample> tex [[texture(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    return float4(tex.sample(s, in.uv).rgb, 1.0);
}
