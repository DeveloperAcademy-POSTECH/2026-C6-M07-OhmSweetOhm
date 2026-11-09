#include "locomotion/RockingStepper.h"

#include <algorithm>
#include <cmath>

namespace tilt::locomotion {
namespace {

constexpr float kDegToRad = 0.01745329251994329577f;

inline int idx(Leg l) { return static_cast<int>(l); }
inline Leg other(Leg l) { return l == Leg::kLeft ? Leg::kRight : Leg::kLeft; }

}  // namespace

const char* phaseName(Phase phase) {
    switch (phase) {
        case Phase::kIdle: return "IDLE";
        case Phase::kSettle: return "SETTLE";
        case Phase::kPush: return "PUSH";
        case Phase::kSwing: return "SWING";
        case Phase::kLand: return "LAND";
        case Phase::kDsp: return "DSP";
        case Phase::kStopped: return "STOPPED";
    }
    return "?";
}

std::array<float, 3> legIk(float x, float z) {
    const float dist = std::min(std::hypot(x, z), kThighMm + kCalfMm - 1e-3f);
    const float c = (dist * dist - kThighMm * kThighMm - kCalfMm * kCalfMm) / (2.0f * kThighMm * kCalfMm);
    const float g = std::acos(std::clamp(c, -1.0f, 1.0f));
    const float psi = std::atan2(x, -z);
    const float t1 = psi - std::atan2(kCalfMm * std::sin(g), kThighMm + kCalfMm * std::cos(g));
    const float hip = -t1, knee = -g;
    return {hip, knee, -(hip + knee)};
}

float standX() {
    const float h = 20.0f * kDegToRad, k = -40.0f * kDegToRad;
    return kThighMm * std::sin(-h) + kCalfMm * std::sin(-(h + k));
}

float standZ() {
    const float h = 20.0f * kDegToRad, k = -40.0f * kDegToRad;
    return -(kThighMm * std::cos(h) + kCalfMm * std::cos(h + k));
}

JointArray standPose() {
    const auto q = legIk(standX(), standZ());
    return {0.0f, q[0], q[1], q[2], 0.0f, q[0], q[1], q[2]};
}

RockingStepper::RockingStepper(const StepperParams& params) : p_(params) {
    const LegTarget stand{standX(), standZ(), 0.0f};
    legs_ = {stand, stand};
    cmd_ = target();
}

void RockingStepper::start(std::uint32_t now_ms, Leg first_stance) {
    const LegTarget stand{standX(), standZ(), 0.0f};
    legs_ = from_ = to_ = {stand, stand};
    moving_ = false;
    stance_ = first_stance;
    steps_ = 0;
    peak_ = last_peak_ = 0.0f;
    push_now_ = p_.push_ext_mm;
    stop_requested_ = stop_step_ = false;
    T_ = 1; tm_ = now_ms;
    enter(Phase::kSettle, now_ms);
    cmd_ = target();
}

void RockingStepper::abort() {
    const LegTarget stand{standX(), standZ(), 0.0f};
    legs_ = {stand, stand};
    moving_ = false;
    phase_ = Phase::kStopped;
    phase_changed_ = true;
}

void RockingStepper::enter(Phase phase, std::uint32_t t) {
    phase_ = phase; t0_ = t; phase_changed_ = true;
}

void RockingStepper::move(std::uint32_t t, const std::array<LegTarget, 2>& to, std::uint32_t duration_ms) {
    from_ = legs_; to_ = to; T_ = std::max<std::uint32_t>(1, duration_ms); tm_ = t; moving_ = true;
}

void RockingStepper::interp(std::uint32_t t) {
    if (!moving_) return;
    float s = std::min(1.0f, static_cast<float>(t - tm_) / static_cast<float>(T_));
    s = s * s * s * (10.0f - 15.0f * s + 6.0f * s * s);
    for (int k = 0; k < 2; ++k) {
        legs_[k].x_mm = from_[k].x_mm + (to_[k].x_mm - from_[k].x_mm) * s;
        legs_[k].z_mm = from_[k].z_mm + (to_[k].z_mm - from_[k].z_mm) * s;
        legs_[k].hip_roll_rad = from_[k].hip_roll_rad + (to_[k].hip_roll_rad - from_[k].hip_roll_rad) * s;
    }
}

void RockingStepper::push(std::uint32_t t) {
    const Leg st = stance_, sw = other(st);
    auto tgt = legs_;
    tgt[idx(sw)].z_mm = standZ() - push_now_;     // longer
    tgt[idx(st)].z_mm = standZ() + p_.push_sink_mm;  // shorter
    move(t, tgt, p_.t_push_ms);
}

void RockingStepper::update(std::uint32_t t, float roll_deg, float rate_dps, bool rate_valid) {
    phase_changed_ = false;
    if (phase_ == Phase::kIdle || phase_ == Phase::kStopped) return;
    const Leg st = stance_, sw = other(st);
    const float toward = st == Leg::kLeft ? roll_deg : -roll_deg;   // tilt toward stance foot
    const float trate = st == Leg::kLeft ? rate_dps : -rate_dps;
    const std::uint32_t el = t - t0_;
    if (phase_ == Phase::kPush || phase_ == Phase::kSwing || phase_ == Phase::kLand)
        peak_ = std::max(peak_, toward);

    switch (phase_) {
        case Phase::kSettle:
            if (el > p_.settle_ms) { enter(Phase::kPush, t); push(t); }
            break;
        case Phase::kPush:
            if (toward > p_.roll_trig_deg || el > p_.timeout_ms) {
                enter(Phase::kSwing, t);
                stop_step_ = stop_requested_;
                const float stride = swingStride();
                auto tgt = legs_;
                const float hr = p_.hip_roll_swing_deg * kDegToRad * (sw == Leg::kLeft ? 1.0f : -1.0f);
                tgt[idx(sw)] = {standX() + stride / 2, standZ() + p_.lift_mm, hr};
                tgt[idx(st)] = {standX() - stride / 2, standZ(), 0.0f};  // nominal height + sweep
                move(t, tgt, p_.t_lift_ms);
            }
            break;
        case Phase::kSwing: {
            bool cond;
            if (p_.land_mode == LandMode::kRate && rate_valid) cond = trate < p_.rate_land_dps;
            else if (p_.land_mode == LandMode::kLevel) cond = toward < p_.roll_land_deg;
            else cond = peak_ - toward > p_.land_drop_deg;
            if ((el > p_.t_swing_min_ms && cond) || el > p_.timeout_ms) {
                enter(Phase::kLand, t);
                const float stride = stop_step_ ? 0.0f : p_.stride_mm;
                auto tgt = legs_;
                tgt[idx(sw)] = {standX() + stride / 2, standZ(), 0.0f};
                move(t, tgt, p_.t_land_ms);
            }
            break;
        }
        case Phase::kLand:
            if (el > p_.t_land_ms) enter(Phase::kDsp, t);
            break;
        case Phase::kDsp:
            if (el > p_.t_dsp_ms) {
                stance_ = sw; ++steps_;
                last_peak_ = peak_;
                if (p_.roll_target_deg > 0.0f)
                    push_now_ = std::min(p_.push_max_mm,
                        std::max(0.0f, push_now_ + p_.k_push * (p_.roll_target_deg - peak_)));
                peak_ = 0.0f;
                if (stop_step_) {
                    // Legs are nominally back at stand; snap any unfinished sweep (a swing shorter
                    // than t_lift freezes the stance interpolation, as in the reference) and let
                    // the rate limiter slew the command there.
                    const LegTarget stand{standX(), standZ(), 0.0f};
                    legs_ = {stand, stand}; moving_ = false;
                    enter(Phase::kStopped, t);
                    return;
                }
                enter(Phase::kPush, t); push(t);
            }
            break;
        default: break;
    }
    interp(t);
}

JointArray RockingStepper::target() const {
    JointArray q{};
    for (int k = 0; k < 2; ++k) {
        const auto j = legIk(legs_[k].x_mm, legs_[k].z_mm);
        q[k * 4 + 0] = legs_[k].hip_roll_rad;
        q[k * 4 + 1] = j[0];
        q[k * 4 + 2] = j[1];
        q[k * 4 + 3] = j[2];
    }
    return q;
}

const JointArray& RockingStepper::limit(float dt_s) {
    const auto tgt = target();
    const float step = p_.vmax_deg_s * kDegToRad * dt_s;
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        cmd_[j] += std::clamp(tgt[j] - cmd_[j], -step, step);
    return cmd_;
}

bool RockingStepper::commandAtTarget(float tol_rad) const {
    const auto tgt = target();
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        if (std::fabs(tgt[j] - cmd_[j]) > tol_rad) return false;
    return true;
}

}  // namespace tilt::locomotion
