//
//  ShaderTypes.h
//  LiquidPlayground
//

#ifndef ShaderTypes_h
#define ShaderTypes_h

#ifdef __METAL_VERSION__
#include <metal_stdlib>
using namespace metal;
#define LP_FLOAT2 float2
#define LP_FLOAT3 float3
#define LP_FLOAT4 float4
#define LP_INT32 int
#define LP_UINT32 uint
#else
#include <simd/simd.h>
#include <stdint.h>
#define LP_FLOAT2 simd_float2
#define LP_FLOAT3 simd_float3
#define LP_FLOAT4 simd_float4
#define LP_INT32 int32_t
#define LP_UINT32 uint32_t
#endif

#define LP_MAX_ELEMENTS 48
#define LP_MAX_PALETTE 6
#define LP_JFA_SIZE 256
#define LP_MAX_JFA_SLOTS 16
#define LP_MAX_POLY_POINTS 160

// Shape types shared between Swift and Metal
#define LP_SHAPE_CIRCLE       0
#define LP_SHAPE_CAPSULE      1
#define LP_SHAPE_ROUNDED_RECT 2
#define LP_SHAPE_SQUIRCLE     3
#define LP_SHAPE_POLYGON      4
#define LP_SHAPE_STAR         5
#define LP_SHAPE_RING         6
#define LP_SHAPE_HEART        7
#define LP_SHAPE_ORGANIC_BLOB 8
#define LP_SHAPE_CUSTOM_JFA   9

typedef struct {
    LP_FLOAT2 centerPx;
    LP_FLOAT2 halfSizePx;
    LP_FLOAT4 color;          // rgb + tintOpacity in .w
    LP_FLOAT4 shapeParams;    // x: cornerRadiusPx, y: sides/points, z: innerRatio/ringThick, w: lobes/aspect
    LP_FLOAT4 opticalParams;  // x: rotationRad, y: bevelScale, z: opticalDensity, w: waviness
    LP_INT32  shapeType;
    LP_INT32  jfaSlot;        // -1 when analytic
    LP_INT32  _pad0;
    LP_INT32  _pad1;
} OpticalElementGPU;

typedef struct {
    LP_FLOAT2 resolution;
    LP_FLOAT2 rippleOrigin;
    LP_FLOAT3 lightDir;       // 16-byte aligned in simd_float3
    float     mergeAlpha;
    float     swirlBeta;
    float     ior;
    float     dispersion;
    float     bevelHeightPx;
    float     frostAmount;
    float     time;
    LP_INT32  elementCount;
    LP_INT32  _pad0;
} MercuryUniforms;

typedef struct {
    LP_FLOAT2 resolution;
    LP_FLOAT2 quadOriginPx;
    LP_FLOAT2 quadSizePx;
    LP_FLOAT2 _pad0;
    LP_FLOAT3 lightDir;
    float     opticalDensity;
    float     ior;
    float     dispersion;
    float     bevelHeightPx;
    float     shadowCausticIntensity;
    OpticalElementGPU element;
} StainedQuadUniforms;

typedef struct {
    LP_FLOAT2 resolution;
    LP_FLOAT2 rippleOrigin;
    float     time;
    float     rippleAge;
    float     tileScale;
    float     strokeWidth;
    float     density;
    float     rotationRad;
    float     warpAmplitude;
    float     warpFrequency;
    float     cornerSoftness;
    float     brightness;
    float     contrast;
    float     saturation;
    float     flowAngleRad;
    float     speed;
    LP_INT32  generatorIndex;
    LP_INT32  motionStyle;
    LP_INT32  symmetryFold;
    LP_INT32  paletteCount;
    LP_INT32  pureBlackOLED;
    LP_INT32  touchRippleEnabled;
    LP_UINT32 seed;
    LP_INT32  _pad0;
    LP_FLOAT4 palette[LP_MAX_PALETTE];
} PatternUniforms;

typedef struct {
    LP_FLOAT2 resolution;
    LP_FLOAT2 sourceSize;
    float     blurAmount;
    float     brightness;
    float     contrast;
    float     saturation;
} ImageFinishUniforms;

typedef struct {
    LP_INT32 pointCount;
    LP_INT32 textureSize;
    LP_INT32 jumpStep;
    LP_INT32 slotIndex;
} JFAUniforms;

#endif /* ShaderTypes_h */
