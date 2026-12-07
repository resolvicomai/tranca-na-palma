#include "recognition.h"
#include <math.h>

bool detect_clap(clap_detector_t *d, const int16_t samples[AUDIO_BLOCK],
                 uint32_t block_ms, uint32_t *clap_ms) {
    float total = 0, high = 0, low = 0, sum_low = 0, sum = 0;
    for (int i = 0; i < AUDIO_BLOCK; i++) {
        float x = samples[i];
        float dx = x - d->previous_sample;
        d->low_stage1 += 0.30f * (x - d->low_stage1);
        d->low_stage2 += 0.30f * (d->low_stage1 - d->low_stage2);
        low += d->low_stage2 * d->low_stage2;
        sum_low += d->low_stage2;
        sum += x;
        total += x * x;
        high += dx * dx;
        d->previous_sample = samples[i];
    }
    float mean = sum / AUDIO_BLOCK;
    float ac = sqrtf(fmaxf(0, total / AUDIO_BLOCK - mean * mean));
    float level = sqrtf(high / AUDIO_BLOCK);
    float mean_low = sum_low / AUDIO_BLOCK;
    float bass = sqrtf(fmaxf(0, low / AUDIO_BLOCK - mean_low * mean_low));
    if (d->block_count == 0) d->background = fmaxf(30, level);
    d->block_count++;

    bool found = false;
    float floor = fmaxf(d->background, 26);
    if (d->candidate) {
        if (level > d->burst_peak) d->burst_peak = level;
        uint32_t age = block_ms - d->onset;
        bool faded = level < fmaxf(d->burst_peak * 0.53f, d->onset_floor * 2.0f);
        if (age >= 8 && age <= 104 && faded) {
            *clap_ms = d->onset;
            d->had_clap = true;
            d->last_clap = d->onset;
            d->candidate = false;
            found = true;
        } else if (age > 104) {
            d->candidate = false;
        }
    } else {
        bool outside_echo = !d->had_clap || block_ms - d->last_clap >= MIN_GAP_MS;
        bool sudden = level > fmaxf(185, floor * 4.0f) && level > d->previous_level * 1.7f + 20;
        /* A sharp handclap contains more fast-changing energy than voiced syllables. */
        /* Voicing raises total RMS. A large, fast rise in high-frequency
           energy can still be a clap even when its fraction of total is lower. */
        bool strong_edge = level > fmaxf(800, floor * 4.5f) && level > 2.6f * d->previous_level;
        float high_fraction = strong_edge ? 0.33f : 0.50f;
        bool broadband = level > ac * high_fraction && bass > ac * (strong_edge ? 0.10f : 0.16f);
        if (d->block_count > 55 && outside_echo && sudden && broadband) {
            d->onset = block_ms;
            d->onset_floor = floor;
            d->burst_peak = level;
            d->candidate = true;
        } else {
            float capped = fminf(level, floor * 2.9f + 10);
            float weight = capped < d->background ? 0.065f : 0.035f;
            d->background += weight * (capped - d->background);
        }
    }
    d->previous_level = level;
    return found;
}

bool plausible_rhythm(rhythm_t rhythm) {
    return rhythm.first_ms >= MIN_GAP_MS && rhythm.first_ms <= MAX_GAP_MS &&
           rhythm.second_ms >= MIN_GAP_MS && rhythm.second_ms <= MAX_GAP_MS;
}

bool same_rhythm(rhythm_t ref, rhythm_t offered) {
    if (!plausible_rhythm(ref) || !plausible_rhythm(offered)) return false;
    float duration = ref.first_ms + ref.second_ms;
    float speed = (offered.first_ms + offered.second_ms) / duration;
    if (speed < 0.72f || speed > 1.38f) return false;
    /* Both the rhythm shape and its approximate tempo must agree. */
    float scaled_first = offered.first_ms / speed;
    return fabsf(scaled_first - ref.first_ms) <= 45 + 0.16f * fminf(ref.first_ms, ref.second_ms);
}
