//
//  AudioDSPRender.c
//  LiquidPlayground
//
//  Pure C lock-free real-time synthesizer for AVAudioSourceNode.
//

#include "AudioDSPBridge.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#define LP_AUDIO_MAX_VOICES 16
#define LP_SFX_RING_SIZE 32

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

typedef struct {
    int32_t active;
    float phase;
    float modPhase;
    float freqHz;
    float startFreqHz;
    float endFreqHz;
    float ageSec;
    float durationSec;
    float amplitude;
    float fmRatio;
    int32_t waveform;
    float svfLow;
    float svfBand;
    float filterHz;
} LPVoice;

struct LiquidDSPState {
    _Atomic int32_t continuousActive;
    _Atomic float targetFreqHz;
    _Atomic float targetFilterHz;
    _Atomic float filterResonance;
    _Atomic int32_t waveform;
    _Atomic float fmRatio;
    _Atomic float pulseWidth;
    _Atomic float portamentoSec;
    _Atomic float attackSec;
    _Atomic float releaseSec;
    _Atomic float masterVolume;

    _Atomic uint32_t ringWriteIndex;
    _Atomic uint32_t ringReadIndex;
    LPSFXEvent ring[LP_SFX_RING_SIZE];

    double sampleRate;
    float contPhase;
    float contModPhase;
    float contCurrentFreqHz;
    float contCurrentFilterHz;
    float contEnv;
    float contSvfLow;
    float contSvfBand;
    uint32_t rngState;
    float pinkB0, pinkB1, pinkB2;
    LPVoice voices[LP_AUDIO_MAX_VOICES];
};

static inline float lp_clampf(float x, float lo, float hi) {
    return x < lo ? lo : (x > hi ? hi : x);
}

static inline float lp_next_pink_noise(LiquidDSPState *s) {
    uint32_t x = s->rngState;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    s->rngState = x ? x : 0x12345678u;
    float white = ((float)(x & 0xFFFFu) / 32767.5f) - 1.0f;

    s->pinkB0 = 0.99765f * s->pinkB0 + white * 0.0990460f;
    s->pinkB1 = 0.96300f * s->pinkB1 + white * 0.2965164f;
    s->pinkB2 = 0.57000f * s->pinkB2 + white * 1.0526913f;
    return (s->pinkB0 + s->pinkB1 + s->pinkB2 + white * 0.1848f) * 0.22f;
}

static inline float lp_osc_sample(
    int32_t waveform,
    float phase,
    float *modPhase,
    float modInc,
    float fmRatio,
    float pulseWidth,
    float envNorm,
    LiquidDSPState *s
) {
    float twoPi = (float)(2.0 * M_PI);
    switch (waveform) {
        case 0:
            return sinf(phase * twoPi);
        case 1: {
            float t = phase - floorf(phase);
            return 1.0f - 4.0f * fabsf(t - 0.5f);
        }
        case 2: {
            float t = phase - floorf(phase);
            return 2.0f * t - 1.0f;
        }
        case 3:
            return (phase - floorf(phase)) < 0.5f ? 0.85f : -0.85f;
        case 4: {
            float pw = lp_clampf(pulseWidth, 0.08f, 0.92f);
            return (phase - floorf(phase)) < pw ? 0.85f : -0.85f;
        }
        case 5: {
            *modPhase += modInc * fmRatio;
            if (*modPhase >= 1.0f) *modPhase -= floorf(*modPhase);
            float modIndex = 1.65f * (0.25f + 0.75f * envNorm);
            float mod = sinf((*modPhase) * twoPi) * modIndex;
            return sinf(phase * twoPi + mod);
        }
        case 6: {
            float h1 = sinf(phase * twoPi);
            float h2 = sinf(phase * 2.0f * twoPi) * 0.35f * envNorm;
            float h3 = sinf(phase * 4.0f * twoPi) * 0.14f * envNorm * envNorm;
            return (h1 + h2 + h3) * 0.78f;
        }
        default:
            return lp_next_pink_noise(s);
    }
}

static inline float lp_svf_process(
    float input,
    float cutoffHz,
    float resonance,
    float sampleRate,
    int32_t bandpass,
    float *low,
    float *band
) {
    float clampedCutoff = lp_clampf(cutoffHz, 80.0f, sampleRate * 0.42f);
    float f = 2.0f * sinf((float)M_PI * clampedCutoff / sampleRate);
    float q = 1.0f - lp_clampf(resonance, 0.05f, 0.92f) * 0.88f;
    float high = input - (*low) - q * (*band);
    *band += f * high;
    *low += f * (*band);
    return bandpass ? (*band * 1.4f) : (*low);
}

LiquidDSPState *lp_dsp_create(double sampleRate) {
    LiquidDSPState *state = (LiquidDSPState *)calloc(1, sizeof(LiquidDSPState));
    if (!state) return NULL;
    state->sampleRate = sampleRate > 8000.0 ? sampleRate : 48000.0;
    state->rngState = 0x9E3779B9u;
    atomic_init(&state->continuousActive, 0);
    atomic_init(&state->targetFreqHz, 440.0f);
    atomic_init(&state->targetFilterHz, 2800.0f);
    atomic_init(&state->filterResonance, 0.35f);
    atomic_init(&state->waveform, 5);
    atomic_init(&state->fmRatio, 2.76f);
    atomic_init(&state->pulseWidth, 0.35f);
    atomic_init(&state->portamentoSec, 0.035f);
    atomic_init(&state->attackSec, 0.014f);
    atomic_init(&state->releaseSec, 0.16f);
    atomic_init(&state->masterVolume, 0.72f);
    atomic_init(&state->ringWriteIndex, 0);
    atomic_init(&state->ringReadIndex, 0);
    state->contCurrentFreqHz = 440.0f;
    state->contCurrentFilterHz = 2800.0f;
    return state;
}

void lp_dsp_destroy(LiquidDSPState *state) {
    if (state) free(state);
}

void lp_dsp_set_sample_rate(LiquidDSPState *state, double sampleRate) {
    if (!state) return;
    state->sampleRate = sampleRate > 8000.0 ? sampleRate : 48000.0;
}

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
) {
    if (!state) return;
    atomic_store_explicit(&state->masterVolume, masterVolume, memory_order_relaxed);
    atomic_store_explicit(&state->waveform, waveform, memory_order_relaxed);
    atomic_store_explicit(&state->fmRatio, fmRatio, memory_order_relaxed);
    atomic_store_explicit(&state->pulseWidth, pulseWidth, memory_order_relaxed);
    atomic_store_explicit(&state->portamentoSec, portamentoSec, memory_order_relaxed);
    atomic_store_explicit(&state->attackSec, attackSec, memory_order_relaxed);
    atomic_store_explicit(&state->releaseSec, releaseSec, memory_order_relaxed);
    atomic_store_explicit(&state->filterResonance, filterResonance, memory_order_relaxed);
    atomic_store_explicit(&state->targetFilterHz, filterCutoff, memory_order_relaxed);
}

void lp_dsp_set_continuous_active(LiquidDSPState *state, int32_t active) {
    if (!state) return;
    atomic_store_explicit(&state->continuousActive, active, memory_order_relaxed);
}

void lp_dsp_update_continuous_targets(LiquidDSPState *state, float targetFreqHz, float targetFilterHz) {
    if (!state) return;
    atomic_store_explicit(&state->targetFreqHz, targetFreqHz, memory_order_relaxed);
    atomic_store_explicit(&state->targetFilterHz, targetFilterHz, memory_order_relaxed);
}

void lp_dsp_push_event(LiquidDSPState *state, LPSFXEvent event) {
    if (!state) return;
    uint32_t writeIdx = atomic_load_explicit(&state->ringWriteIndex, memory_order_relaxed);
    uint32_t readIdx = atomic_load_explicit(&state->ringReadIndex, memory_order_acquire);
    uint32_t nextIdx = (writeIdx + 1u) % LP_SFX_RING_SIZE;
    if (nextIdx == readIdx) return;
    state->ring[writeIdx] = event;
    atomic_store_explicit(&state->ringWriteIndex, nextIdx, memory_order_release);
}

void lp_dsp_render_stereo(
    LiquidDSPState *state,
    float *outLeft,
    float *outRight,
    uint32_t frameCount
) {
    if (!state || !outLeft) return;

    float sr = (float)state->sampleRate;
    float dt = 1.0f / sr;

    uint32_t rIdx = atomic_load_explicit(&state->ringReadIndex, memory_order_relaxed);
    uint32_t wIdx = atomic_load_explicit(&state->ringWriteIndex, memory_order_acquire);
    while (rIdx != wIdx) {
        LPSFXEvent ev = state->ring[rIdx];
        rIdx = (rIdx + 1u) % LP_SFX_RING_SIZE;

        int chosenSlot = 0;
        float oldestAge = -1.0f;
        for (int v = 0; v < LP_AUDIO_MAX_VOICES; ++v) {
            if (!state->voices[v].active) {
                chosenSlot = v;
                break;
            }
            if (state->voices[v].ageSec > oldestAge) {
                oldestAge = state->voices[v].ageSec;
                chosenSlot = v;
            }
        }
        LPVoice *voice = &state->voices[chosenSlot];
        voice->active = 1;
        voice->phase = 0.0f;
        voice->modPhase = 0.0f;
        voice->freqHz = lp_clampf(ev.freqHz, 40.0f, 8000.0f);
        voice->startFreqHz = voice->freqHz;
        voice->endFreqHz = lp_clampf(ev.endFreqHz, 40.0f, 8000.0f);
        voice->ageSec = 0.0f;
        voice->durationSec = ev.durationSec > 0.01f ? ev.durationSec : 0.08f;
        voice->amplitude = lp_clampf(ev.amplitude, 0.0f, 1.0f);
        voice->fmRatio = ev.fmRatio > 0.1f ? ev.fmRatio : 2.76f;
        voice->waveform = ev.waveform;
        voice->svfLow = 0.0f;
        voice->svfBand = 0.0f;
        voice->filterHz = ev.filterHz > 100.0f ? ev.filterHz : 4800.0f;
    }
    atomic_store_explicit(&state->ringReadIndex, rIdx, memory_order_release);

    int32_t contActive = atomic_load_explicit(&state->continuousActive, memory_order_relaxed);
    float targetFreq = atomic_load_explicit(&state->targetFreqHz, memory_order_relaxed);
    float targetFilter = atomic_load_explicit(&state->targetFilterHz, memory_order_relaxed);
    float res = atomic_load_explicit(&state->filterResonance, memory_order_relaxed);
    int32_t wf = atomic_load_explicit(&state->waveform, memory_order_relaxed);
    float fmRatio = atomic_load_explicit(&state->fmRatio, memory_order_relaxed);
    float pw = atomic_load_explicit(&state->pulseWidth, memory_order_relaxed);
    float glideSec = fmaxf(atomic_load_explicit(&state->portamentoSec, memory_order_relaxed), 0.001f);
    float attackSec = fmaxf(atomic_load_explicit(&state->attackSec, memory_order_relaxed), 0.002f);
    float releaseSec = fmaxf(atomic_load_explicit(&state->releaseSec, memory_order_relaxed), 0.008f);
    float masterVol = lp_clampf(atomic_load_explicit(&state->masterVolume, memory_order_relaxed), 0.0f, 1.0f);

    float freqCoeff = 1.0f - expf(-dt / glideSec);
    float filterCoeff = 1.0f - expf(-dt / 0.015f);
    float atkStep = dt / attackSec;
    float relStep = dt / releaseSec;

    for (uint32_t i = 0; i < frameCount; ++i) {
        float mix = 0.0f;

        if (contActive) {
            state->contEnv = fminf(1.0f, state->contEnv + atkStep);
        } else {
            state->contEnv = fmaxf(0.0f, state->contEnv - relStep);
        }

        if (state->contEnv > 0.0001f) {
            state->contCurrentFreqHz += (targetFreq - state->contCurrentFreqHz) * freqCoeff;
            state->contCurrentFilterHz += (targetFilter - state->contCurrentFilterHz) * filterCoeff;

            float phaseInc = state->contCurrentFreqHz * dt;
            state->contPhase += phaseInc;
            if (state->contPhase >= 1.0f) state->contPhase -= floorf(state->contPhase);

            float raw = lp_osc_sample(
                wf,
                state->contPhase,
                &state->contModPhase,
                phaseInc,
                fmRatio,
                pw,
                state->contEnv,
                state
            );
            float filtered = lp_svf_process(
                raw,
                state->contCurrentFilterHz,
                res,
                sr,
                wf == 7 ? 1 : 0,
                &state->contSvfLow,
                &state->contSvfBand
            );
            mix += filtered * state->contEnv * 0.28f;
        }

        for (int v = 0; v < LP_AUDIO_MAX_VOICES; ++v) {
            LPVoice *voice = &state->voices[v];
            if (!voice->active) continue;

            float normAge = voice->ageSec / voice->durationSec;
            if (normAge >= 1.0f) {
                voice->active = 0;
                continue;
            }

            float curFreq = voice->startFreqHz + (voice->endFreqHz - voice->startFreqHz) * normAge;
            float inc = curFreq * dt;
            voice->phase += inc;
            if (voice->phase >= 1.0f) voice->phase -= floorf(voice->phase);

            float atk = fminf(1.0f, voice->ageSec / 0.004f);
            float dec = expf(-normAge * 4.5f) * (1.0f - normAge);
            float env = atk * dec;

            float raw = lp_osc_sample(
                voice->waveform,
                voice->phase,
                &voice->modPhase,
                inc,
                voice->fmRatio,
                0.35f,
                env,
                state
            );
            float filtered = lp_svf_process(
                raw,
                voice->filterHz,
                0.28f,
                sr,
                voice->waveform == 7 ? 1 : 0,
                &voice->svfLow,
                &voice->svfBand
            );
            mix += filtered * env * voice->amplitude * 0.42f;
            voice->ageSec += dt;
        }

        float outSample = tanhf(mix * masterVol * 1.25f);
        outLeft[i] = outSample;
        if (outRight != NULL) {
            outRight[i] = outSample;
        }
    }
}
