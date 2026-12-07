#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

enum { AUDIO_BLOCK = 128, MIN_GAP_MS = 160, MAX_GAP_MS = 1700 };
typedef struct {
    float background, previous_level, burst_peak, onset_floor, low_stage1, low_stage2;
    int16_t previous_sample;
    uint32_t block_count, onset, last_clap;
    bool candidate, had_clap;
} clap_detector_t;

typedef struct { uint16_t first_ms, second_ms; } rhythm_t;

/* 128 samples at 16 kHz, uniformly spaced in audio time. */
bool detect_clap(clap_detector_t *d, const int16_t samples[AUDIO_BLOCK],
                 uint32_t block_ms, uint32_t *clap_ms);
bool plausible_rhythm(rhythm_t rhythm);
bool same_rhythm(rhythm_t reference, rhythm_t offered);
