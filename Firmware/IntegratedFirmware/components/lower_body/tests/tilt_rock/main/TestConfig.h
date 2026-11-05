#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>

#include "gait/DcmStepping.h"
#include "gait/GaitFeedback.h"
#include "gait/WalkStride.h"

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

inline float phaseOmega(std::uint32_t full_period_ms) {
    return kTwoPi * 1000.0f / static_cast<float>(full_period_ms);
}

// Console edits keep a complete rise and fall inside the sequential half-cycle.
inline void normalizeTiming(gait::Params& p) {
    p.lift_rise_ms = std::clamp<std::uint32_t>(p.lift_rise_ms, 20u, 400u);
    p.lift_fall_ms = std::clamp<std::uint32_t>(p.lift_fall_ms, 20u, 400u);
    // Reserve at least 100 ms for the horizontal swing after foot clearance.
    p.open_hold_ms = std::clamp<std::uint32_t>(p.open_hold_ms, p.lift_rise_ms + kMinAdvanceMs, 500u);
    p.start_hold_ms = p.open_hold_ms;
    p.landing_settle_ms = 50;
    p.swing_min_ms = p.open_hold_ms;
    p.swing_max_ms = p.open_hold_ms + 150;
    const auto min_period = std::max<std::uint32_t>(120u,
        p.open_hold_ms + p.lift_fall_ms + p.landing_settle_ms);
    p.open_period_ms = std::clamp<std::uint32_t>(p.open_period_ms, min_period, 1200u);
}

inline bool poseFits(const gait::JointArray& q, float roll_margin_deg,
                     float pitch_margin_deg) {
    for (int j = 0; j < tilt::NUM_JOINTS; ++j) {
        const int axis = tilt::jointIndexInLeg(j);
        const float margin = (axis == 0 ? roll_margin_deg :
                              axis == 1 ? pitch_margin_deg : 0.0f) * tilt::DEG2RAD;
        const auto& limit = tilt::jointLimit(j);
        if (!std::isfinite(q[j]) || q[j] - margin < limit.minimum_rad ||
            q[j] + margin > limit.maximum_rad) return false;
    }
    return true;
}

// Check the full fold and both signs of enabled feedback before accepting edits.
// Every written output (including walk IK) is still checked by withinLimits().
inline bool liftSettingsFit(const gait::Params& p, const gait::FeedbackParams& fb) {
    const float extra = fb.amp_enabled ? fb.amp_max_deg : 0.0f;
    const float roll_margin = (fb.trim_enabled ? fb.roll_trim_max_deg : 0.0f) +
                             (fb.damp_enabled ? fb.damp_max_deg : 0.0f);
    const float pitch_margin = (fb.trim_enabled && fb.pitch_trim_enabled ?
                               fb.pitch_trim_max_deg : 0.0f) +
                              (fb.damp_enabled ? fb.damp_max_deg : 0.0f);
    if (!std::isfinite(p.lift_deg) || p.lift_deg < extra) return false;
    const auto stand = gait::standPose(p.reverse_pitch);
    if (!poseFits(stand, roll_margin, pitch_margin)) return false;
    for (const auto side : {gait::Side::kLeft, gait::Side::kRight}) {
        auto q = stand;
        gait::addLift(q, side, (p.lift_deg + extra) * tilt::DEG2RAD,
                      p.lift_mode, p.reverse_pitch);
        if (!poseFits(q, roll_margin, pitch_margin)) return false;
    }
    return true;
}

}  // namespace tilt_rock_test
