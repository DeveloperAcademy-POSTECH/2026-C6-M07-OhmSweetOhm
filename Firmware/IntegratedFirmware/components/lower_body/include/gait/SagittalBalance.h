#pragma once

#include <array>
#include "locomotion/RockingStepper.h"
#include "locomotion/WalkExperiment.h"

namespace tilt::locomotion {

struct SagittalBalanceOutput {
    float pitch_f = 0.0f;
    float gyro_y_f = 0.0f;
    float stance_deg = 0.0f;  // Clamped feedback target before lean and slew.
    float swing_deg = 0.0f;
    float lean_deg = 0.0f;    // Body lean, positive forward.
    std::array<float, 2> ankle_deg{};
};

class SagittalBalance {
public:
    void reset(float standing_pitch_deg);
    SagittalBalanceOutput update(const SagittalBalanceParams& params, float pitch_deg,
                                 float gyro_y_dps, float dt_s, std::uint32_t walk_ms,
                                 Phase phase, Leg stance, std::uint32_t land_ms, float lean_deg);

private:
    SagittalBalanceOutput output_{};
    Phase previous_phase_ = Phase::kIdle;
    Leg landed_ = Leg::kRight;
    std::uint32_t blend_started_ms_ = 0;
    bool blending_ = false;
};

}  // namespace tilt::locomotion
