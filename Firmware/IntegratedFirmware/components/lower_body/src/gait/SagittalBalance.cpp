#include "gait/SagittalBalance.h"

#include <algorithm>
#include <cmath>

namespace tilt::locomotion {
namespace {

float lowPass(float previous, float sample, float hz, float dt_s) {
    constexpr float kTwoPi = 6.28318530718f;
    return previous + (sample - previous) * (1.0f - std::exp(-kTwoPi * hz * dt_s));
}

}  // namespace

void SagittalBalance::reset(float standing_pitch_deg) {
    *this = {};
    output_.pitch_f = standing_pitch_deg;
}

SagittalBalanceOutput SagittalBalance::update(const SagittalBalanceParams& p, float pitch_deg,
                                             float gyro_y_dps, float dt_s, std::uint32_t walk_ms,
                                             Phase phase, Leg stance, std::uint32_t land_ms,
                                             float lean_deg) {
    if (!p.enabled()) return {};
    output_.pitch_f = lowPass(output_.pitch_f, pitch_deg, p.pitch_lpf_hz, dt_s);
    output_.gyro_y_f = lowPass(output_.gyro_y_f, gyro_y_dps, p.gyro_lpf_hz, dt_s);
    const bool active = phase != Phase::kStopped && phase != Phase::kIdle;
    const bool single_support = phase == Phase::kSwing || phase == Phase::kLand;
    const auto swing = stance == Leg::kLeft ? Leg::kRight : Leg::kLeft;

    // Positive nose-down rate/error requests positive ankle pitch, which
    // rotates the body backward about a planted foot.
    const float damp = p.damp_enabled ? p.kd_deg_per_dps * output_.gyro_y_f : 0.0f;
    const float angle = p.angle_enabled ? p.kp_deg_per_deg * (output_.pitch_f - p.pitch_ref_deg) : 0.0f;
    const float level = p.swing_level_enabled ? -p.swing_level_gain * pitch_deg : 0.0f;
    output_.stance_deg = active ? std::clamp(damp + angle, -p.stance_max_deg, p.stance_max_deg) : 0.0f;
    output_.swing_deg = single_support ? std::clamp(level, -p.swing_max_deg, p.swing_max_deg) : 0.0f;
    output_.lean_deg = active ? lean_deg : 0.0f;

    if (phase == Phase::kDsp && previous_phase_ == Phase::kLand) {
        landed_ = swing;
        blend_started_ms_ = walk_ms;
        blending_ = land_ms != 0;
    }
    // Default DSP is shorter than the blend. Follow the landed foot through
    // the next phase as it becomes the new stance foot.
    blending_ = blending_ && active && walk_ms - blend_started_ms_ < land_ms;
    if (blending_) output_.swing_deg = std::clamp(level, -p.swing_max_deg, p.swing_max_deg);
    previous_phase_ = phase;

    const float max_delta = p.slew_deg_s * dt_s;
    for (const auto leg : {Leg::kLeft, Leg::kRight}) {
        float target = single_support && leg == swing ? output_.swing_deg : output_.stance_deg;
        if (blending_ && leg == landed_) {
            const float s = static_cast<float>(walk_ms - blend_started_ms_) / static_cast<float>(land_ms);
            target = output_.swing_deg + s * (output_.stance_deg - output_.swing_deg);
        }
        target -= output_.lean_deg;
        auto& ankle = output_.ankle_deg[static_cast<std::size_t>(leg)];
        const float delta = target - ankle;
        ankle = std::fabs(delta) <= max_delta ? target : ankle + std::clamp(delta, -max_delta, max_delta);
    }
    return output_;
}

}  // namespace tilt::locomotion
