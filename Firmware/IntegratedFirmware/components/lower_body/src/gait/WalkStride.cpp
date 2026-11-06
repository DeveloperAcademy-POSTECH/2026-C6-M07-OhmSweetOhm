#include "gait/WalkStride.h"

#include <algorithm>
#include <cmath>

#include "kinematics/tilt_kinematics.h"

namespace tilt::dcm_gait {
namespace {

Leg toLeg(int i) { return i == 0 ? Leg::LEFT : Leg::RIGHT; }

}  // namespace

WalkStride::WalkStride(const WalkParams& params, bool reverse_pitch)
    : params_(params), reverse_pitch_(reverse_pitch) {
    const JointArray stand = standPose(reverse_pitch_);
    for (int i = 0; i < 2; ++i) {
        float theta[NUM_LEG_JOINTS];
        for (int j = 0; j < NUM_LEG_JOINTS; ++j) theta[j] = stand[i * NUM_LEG_JOINTS + j];
        const Vec3 p = fk_foot(toLeg(i), theta);
        stand_sole_[i] = {p.x, p.y, p.z};
        stand_sole_pitch_[i] = sole_pitch_rad(theta);
        // Same branch as the deltas below.
        const IkResult r = ik_foot(toLeg(i), p, stand_sole_pitch_[i],
                                   reverse_pitch_ ? KneeBranch::kNegative : KneeBranch::kPositive);
        for (int j = 0; j < NUM_LEG_JOINTS; ++j) stand_theta_[i][j] = r.theta[j];
    }
}

void WalkStride::reset() {
    stride_mm_ = 0.0f;
    x_mm_ = {};
    stance_ms_ = {};
    foot_event_ready_ = false;
    event_start_x_ = event_goal_x_ = {};
    foot_stage_ = "idle";
    foot_error_ = "none";
    failed_leg_ = -1;
}

void WalkStride::update(const Command& gait, const Params& gait_params, std::uint32_t dt_ms) {
    if (!gait.running) {
        reset();
        return;
    }
    // Single-leg diagnostics stay in place even if an operator staged a stride.
    const float requested = params_.path == WalkPath::kFootSpace && gait_params.max_steps == 1
        ? 0.0f : params_.stride_target_mm;
    const float target = std::clamp(requested, -params_.stride_max_mm, params_.stride_max_mm);
    const float step = params_.ramp_mm_s * static_cast<float>(dt_ms) / 1000.0f;
    stride_mm_ += std::clamp(target - stride_mm_, -step, step);

    if (params_.path == WalkPath::kFootSpace) {
        updateFootSpace(gait, gait_params);
        return;
    }
    foot_stage_ = "joint-delta";

    const std::uint32_t period = gait_params.open_period_ms;
    const std::uint32_t hold = gait_params.open_hold_ms;
    const float stance_time = static_cast<float>(2 * period > hold ? 2 * period - hold : period);
    for (int i = 0; i < 2; ++i) {
        const bool swinging = gait.phase == Phase::kSwing &&
                              (gait.swing == Side::kLeft ? 0 : 1) == i;
        if (swinging) {
            stance_ms_[i] = 0;
            x_mm_[i] = 0.5f * stride_mm_;
        } else {
            stance_ms_[i] += dt_ms;
            const float frac = std::min(1.0f, static_cast<float>(stance_ms_[i]) / stance_time);
            x_mm_[i] = stride_mm_ * (0.5f - frac);
        }
    }
}

void WalkStride::apply(JointArray& q) const {
    for (int i = 0; i < 2; ++i) {
        if (std::fabs(x_mm_[i]) < 1e-3f) continue;
        const Vec3 target{stand_sole_[i][0] + x_mm_[i], stand_sole_[i][1], stand_sole_[i][2]};
        const IkResult r = ik_foot(toLeg(i), target, stand_sole_pitch_[i],
                                   reverse_pitch_ ? KneeBranch::kNegative : KneeBranch::kPositive);
        if (!r.reachable) continue;
        for (int j = 0; j < NUM_LEG_JOINTS; ++j) {
            q[i * NUM_LEG_JOINTS + j] += r.theta[j] - stand_theta_[i][j];
        }
    }
}

void WalkStride::updateFootSpace(const Command& gait, const Params& gait_params) {
    if (gait.phase == Phase::kSwing) {
        const int swing = gait.swing == Side::kLeft ? 0 : 1;
        if (!foot_event_ready_ || gait.swing != foot_swing_ || gait.steps != foot_event_steps_) {
            foot_event_ready_ = true;
            foot_swing_ = gait.swing;
            foot_event_steps_ = gait.steps;
            event_start_x_ = x_mm_;
            // Latch one step's goal. A live F/B reversal takes effect on the
            // next step instead of moving the landing point halfway through it.
            const bool final_step = gait_params.max_steps > 0 &&
                                    gait.steps + 1 >= gait_params.max_steps;
            const float half = final_step ? 0.0f : 0.5f * stride_mm_;
            event_goal_x_[swing] = half;
            event_goal_x_[1 - swing] = -half;
        }
        const auto rise = gait_params.lift_rise_ms;
        const auto end = std::max(gait_params.open_hold_ms, rise + 1u);
        if (gait.phase_ms <= rise) {
            // Clear the floor before either foot starts its fore-aft sweep.
            x_mm_ = event_start_x_;
            foot_stage_ = "lift";
        } else {
            const float progress = smoothLiftProgress(gait.phase_ms - rise, end - rise);
            for (int leg = 0; leg < 2; ++leg) {
                x_mm_[leg] = event_start_x_[leg] +
                    progress * (event_goal_x_[leg] - event_start_x_[leg]);
            }
            foot_stage_ = "advance";
        }
    } else if (gait.phase == Phase::kDouble) {
        // Keep the swing foot at its forward/backward landing point throughout
        // lowering AND the settled double-support interval. No sweep at contact.
        if (foot_event_ready_) x_mm_ = event_goal_x_;
        foot_stage_ = gait.phase_ms < gait_params.lift_fall_ms ? "lower" : "settle";
    } else {
        foot_stage_ = "idle";
    }
}

bool WalkStride::applyFootSpace(JointArray& q, const JointArray& posture) {
    JointArray candidate = q;
    failed_leg_ = -1;
    foot_error_ = "none";
    for (int leg = 0; leg < 2; ++leg) {
        const int base = leg * NUM_LEG_JOINTS;
        const auto which = toLeg(leg);
        const Vec3 lifted = fk_foot(which, q.data() + base);
        const Vec3 reference = fk_foot(which, posture.data() + base);
        const Vec3 target{reference.x + x_mm_[leg], lifted.y, lifted.z};
        const auto solution = ik_foot(which, target, sole_pitch_rad(q.data() + base),
                                     reverse_pitch_ ? KneeBranch::kNegative : KneeBranch::kPositive);
        if (!solution.reachable) {
            failed_leg_ = leg;
            foot_error_ = "unreachable sole target";
            return false;
        }
        for (int axis = 0; axis < NUM_LEG_JOINTS; ++axis) {
            const float angle = solution.theta[axis];
            const auto& limit = jointLimit(base + axis);
            if (!std::isfinite(angle) || angle < limit.minimum_rad || angle > limit.maximum_rad) {
                failed_leg_ = leg;
                foot_error_ = "IK joint limit";
                return false;
            }
            candidate[base + axis] = angle;
        }
    }
    q = candidate;
    return true;
}

bool WalkStride::applyVerticalLift(JointArray& posture, Side swing, float lift_rad,
                                   float progress) const {
    if (progress <= 0.0f || lift_rad == 0.0f) return true;
    const int leg = swing == Side::kLeft ? 0 : 1;
    const int base = leg * NUM_LEG_JOINTS;
    const auto which = toLeg(leg);
    const auto* angles = posture.data() + base;
    auto sole = fk_foot(which, angles);

    // Preserve the existing lift knob's peak height while making the path
    // vertical at every intermediate target.
    auto lifted = posture;
    addLift(lifted, swing, lift_rad, LiftMode::kVertical, reverse_pitch_);
    const float lifted_z = fk_foot(which, lifted.data() + base).z;
    sole.z += progress * (lifted_z - sole.z);

    const auto knee_branch = reverse_pitch_ ? KneeBranch::kNegative : KneeBranch::kPositive;
    const auto solution = ik_foot(which, sole, sole_pitch_rad(angles), knee_branch);
    if (!solution.reachable) return false;
    std::copy_n(solution.theta, NUM_LEG_JOINTS, posture.data() + base);
    return true;
}

}  // namespace tilt::dcm_gait
