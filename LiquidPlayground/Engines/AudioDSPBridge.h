//
//  AudioDSPBridge.h
//  LiquidPlayground
//
//  Lock-free real-time DSP state shared between Swift and pure C audio render code.
//  Opaque C struct avoids Swift Clang-importer issues with C11 _Atomic fields while
//  guaranteeing zero locks, zero Objective-C/Swift runtime calls, and zero heap
//  allocations inside the AVAudioSourceNode render callback.
//

#ifndef AudioDSPBridge_h
#define AudioDSPBridge_h

#include <stdint.h>

typedef struct LiquidDSPState LiquidDSPState;

typedef struct {
    float freqHz;
    float endFreqHz;
    float durationSec;
    float amplitude;
    float filterHz;
    float fmRatio;
    int32_t waveform;
} LPSFXEvent;

LiquidDSPState *lp_dsp_create(double sampleRate);
void lp_dsp_destroy(LiquidDSPState *state);
void lp_dsp_set_sample_rate(LiquidDSPState *state, double sampleRate);

void lp_dsp_set_params(
    LiquidDSPState *state,
    float masterVolume,
    int32_t waveform,
    float fmRatio,
    float pulseWidth,
    float portamentoSec,
    float attackSec,
    float releaseSec,
    float filterResonance,
    float filterCutoff
);

void lp_dsp_set_continuous_active(LiquidDSPState *state, int32_t active);
void lp_dsp_update_continuous_targets(LiquidDSPState *state, float targetFreqHz, float targetFilterHz);
void lp_dsp_push_event(LiquidDSPState *state, LPSFXEvent event);

void lp_dsp_render_stereo(
    LiquidDSPState *state,
    float *outLeft,
    float *outRight,
    uint32_t frameCount
);

#endif /* AudioDSPBridge_h */
