#pragma once

#include <cstdint>

namespace tilt::locomotion {

struct SagittalBalanceParams {
    bool damp_enabled = false;
    bool angle_enabled = false;
    bool swing_level_enabled = false;
    float kd_deg_per_dps = 0.02f;
    float kp_deg_per_deg = 0.3f;
    float pitch_ref_deg = 0.0f;
    float gyro_lpf_hz = 12.0f;
    float pitch_lpf_hz = 1.0f;
    float swing_level_gain = 0.5f;
    float stance_max_deg = 6.0f;
    float swing_max_deg = 6.0f;
    float slew_deg_s = 200.0f;
    float lean_deg = 0.0f;

    bool enabled() const {
        return damp_enabled || angle_enabled || swing_level_enabled || lean_deg != 0.0f;
    }
};

struct SoftStartParams {
    bool enabled = true;
    std::uint16_t zero_stride_steps = 2;
    float first_push_ext_mm = 1.0f;
    std::uint32_t lean_ramp_ms = 0;
};

constexpr std::int8_t kWalkHeadPitchMinDeg = -5;
constexpr std::int8_t kWalkHeadPitchMaxDeg = 0;

struct WalkExperimentConfig {
    SagittalBalanceParams balance;
    SoftStartParams soft_start;
    std::int8_t walk_head_pitch_deg = 0;  // Negative offsets lower the head.
};

}  // namespace tilt::locomotion
