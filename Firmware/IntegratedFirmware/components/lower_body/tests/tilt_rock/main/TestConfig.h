#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>

#include "gait/DcmStepping.h"
#include "gait/GaitFeedback.h"
#include "gait/WalkStride.h"
#include "runtime/LowerBodyController.h"

namespace tilt_rock_test {

namespace gait = tilt::dcm_gait;
inline constexpr bool kReversePitch = true;
inline constexpr float kTwoPi = 6.28318530718f;
inline constexpr std::uint32_t kMinAdvanceMs = 100;

inline gait::Params defaultGaitParams() {
    gait::Params p;
    p.reverse_pitch = kReversePitch;
    p.lift_deg = 8.0f;
    p.lift_mode = gait::LiftMode::kVertical;
    p.lift_rise_ms = p.lift_fall_ms = 150;
    p.landing_settle_ms = 50;
    p.open_hold_ms = p.lift_rise_ms + kMinAdvanceMs;
    p.open_period_ms = p.open_hold_ms + p.lift_fall_ms + p.landing_settle_ms;
    p.start_hold_ms = p.swing_min_ms = p.open_hold_ms;
    p.swing_max_ms = p.swing_min_ms + 150;
    p.touchdown_dcm_inside_mm = 16.0f;
    p.auto_first_swing = true;
    p.max_double_fallbacks = 3;
    p.lift_hint_window_ms = 40;
    return p;
}

inline gait::FeedbackParams defaultFeedbackParams() {
    gait::FeedbackParams p;
    p.trim_enabled = p.pitch_trim_enabled = p.amp_enabled = false;
    p.damp_enabled = p.phase_sync_enabled = false;
    // Keep conservative feedback caps independent of hardware limit calibration.
    p.pitch_trim_max_deg = 2.0f;
    p.amp_max_deg = 1.0f;
    p.damp_max_deg = 1.0f;
    return p;
}

inline gait::WalkParams defaultWalkParams() {
    gait::WalkParams p;
    p.stride_target_mm = p.stride_in_place_mm = 0.0f;
    p.path = gait::WalkPath::kFootSpace;
    return p;
}

inline gait::Params legacyRockingGaitParams() {
    auto p = defaultGaitParams();
    p.lift_mode = gait::LiftMode::kFlash;
    p.lift_deg = 15.0f;
    p.lift_rise_ms = p.lift_fall_ms = 120;
    p.open_hold_ms = p.start_hold_ms = 150;
    p.open_period_ms = 300;
    p.landing_settle_ms = 0;
    return p;
}

inline gait::WalkParams legacyRockingWalkParams() {
    auto p = defaultWalkParams();
    p.path = gait::WalkPath::kJointDelta;
    p.stride_target_mm = p.stride_in_place_mm = -2.0f;
    return p;
}

inline float phaseOmega(std::uint32_t full_period_ms) {
    return kTwoPi * 1000.0f / static_cast<float>(full_period_ms);
}

// Console edits keep a complete rise and fall inside the sequential half-cycle.
inline void normalizeTiming(gait::Params& p, bool legacy_rocking = false) {
    p.lift_rise_ms = std::clamp<std::uint32_t>(p.lift_rise_ms, 20u, 400u);
    p.lift_fall_ms = std::clamp<std::uint32_t>(p.lift_fall_ms, 20u, 400u);
    // Foot-space needs time for the horizontal sweep after foot clearance.
    const auto min_hold = p.lift_rise_ms + (legacy_rocking ? 0u : kMinAdvanceMs);
    p.open_hold_ms = std::clamp<std::uint32_t>(p.open_hold_ms, min_hold, 500u);
    p.start_hold_ms = p.open_hold_ms;
    p.landing_settle_ms = legacy_rocking ? 0u : 50u;
    p.swing_min_ms = p.open_hold_ms;
    p.swing_max_ms = p.open_hold_ms + 150;
    const auto min_period = std::max<std::uint32_t>(120u,
        p.open_hold_ms + p.lift_fall_ms + p.landing_settle_ms);
    p.open_period_ms = std::clamp<std::uint32_t>(p.open_period_ms, min_period, 1200u);
}

using tilt::runtime::poseFits;
using tilt::runtime::liftSettingsFit;

}  // namespace tilt_rock_test
