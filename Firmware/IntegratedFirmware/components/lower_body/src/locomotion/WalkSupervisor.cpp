#include "locomotion/WalkSupervisor.h"

#include <algorithm>
#include <cmath>
#include <cstdio>

namespace tilt::locomotion {
namespace { constexpr float kRadToDeg = 57.2957795f; }

void WalkSupervisor::start(std::int64_t now_us) {
    start(now_us, WalkPlan{});
}

void WalkSupervisor::start(std::int64_t now_us, const WalkPlan& plan, float standing_pitch_rad) {
    restoreStride();
    plan_ = plan;
    plan_stop_issued_ = false;
    end_reason_ = WalkEndReason::kNone;
    if (plan_.stride_mm >= 0.0f) {
        stride_overridden_ = true;
        saved_stride_mm_ = gait_.params().stride_mm;
        gait_.params().stride_mm = std::clamp(plan_.stride_mm, 0.0f, safety_.stride_max_mm);
    }
    started_us_ = now_us;
    if (experiment_.balance.enabled()) {
        experiment_.balance.pitch_ref_deg = standing_pitch_rad * kRadToDeg;
        balance_.reset(experiment_.balance.pitch_ref_deg);
    }
    const float push_ext = gait_.params().push_ext_mm;
    if (experiment_.soft_start.enabled) gait_.params().push_ext_mm = experiment_.soft_start.first_push_ext_mm;
    gait_.start(0, Leg::kLeft);
    if (experiment_.soft_start.enabled) gait_.params().push_ext_mm = push_ext;
    run_ = {};
    mode_ = WalkMode::kWalking;
}

void WalkSupervisor::restoreSoftStride() {
    if (!soft_stride_overridden_) return;
    gait_.params().stride_mm = soft_saved_stride_mm_;
    soft_stride_overridden_ = false;
}

void WalkSupervisor::restoreStride() {
    restoreSoftStride();
    if (!stride_overridden_) return;
    gait_.params().stride_mm = saved_stride_mm_;
    stride_overridden_ = false;
}

void WalkSupervisor::finish() {
    restoreStride();
    mode_ = WalkMode::kIdle;
}

void WalkSupervisor::emergencyStop() {
    end_reason_ = WalkEndReason::kFault;
    finish();
}

void WalkSupervisor::abort() {
    gait_.abort();
    restoreStride();
    mode_ = WalkMode::kReturning;
    end_reason_ = WalkEndReason::kAbort;
}

StopRequest WalkSupervisor::requestGracefulStop() {
    if (mode_ != WalkMode::kWalking || gait_.stopRequested()) return StopRequest::kIgnored;
    gait_.requestStop();
    end_reason_ = WalkEndReason::kStopRequest;
    return StopRequest::kRequested;
}

StopRequest WalkSupervisor::requestStop() {
    if (mode_ != WalkMode::kWalking) return StopRequest::kIgnored;
    if (requestGracefulStop() == StopRequest::kRequested) return StopRequest::kRequested;
    abort();
    return StopRequest::kAborted;
}

WalkDecision WalkSupervisor::fault(WalkDecision d, WalkFault reason, const char* text) {
    d.action = WalkAction::kEStop;
    d.fault = reason;
    std::snprintf(d.reason, sizeof(d.reason), "%s", text);
    emergencyStop();
    return d;
}

WalkDecision WalkSupervisor::prepare(const WalkInput& in) {
    WalkDecision d;
    if (mode_ == WalkMode::kIdle) return d;
    // The original control task checks the gap before even reading the IMU.
    if (in.dt_ms > safety_.gap_abort_ms)
        return fault(d, WalkFault::kGap, "control gap > 50 ms while walking");
    if (!in.imu.valid) {
        char reason[128];
        std::snprintf(reason, sizeof(reason), "IMU invalid while walking; consec_fail=%lu last_ok_age_ms=%lld",
                      static_cast<unsigned long>(in.imu_consec_fail),
                      in.imu_last_ok_us == 0 ? -1LL : static_cast<long long>((in.now_us - in.imu_last_ok_us) / 1000));
        return fault(d, WalkFault::kImuInvalid, reason);
    }
    d.roll_deg = in.imu.roll_rad * kRadToDeg;
    d.pitch_deg = in.imu.pitch_rad * kRadToDeg;
    d.rate_dps = in.imu.gyro_rad_s[0] * kRadToDeg;
    if (std::max(std::fabs(in.imu.roll_rad), std::fabs(in.imu.pitch_rad)) > safety_.emergency_tilt_rad)
        return fault(d, WalkFault::kTilt, "tilt > 60 deg");
    run_.max_abs_roll = std::max(run_.max_abs_roll, std::fabs(d.roll_deg));
    run_.max_abs_pitch = std::max(run_.max_abs_pitch, std::fabs(d.pitch_deg));
    if (mode_ == WalkMode::kWalking &&
        std::max(std::fabs(d.roll_deg), std::fabs(d.pitch_deg)) > safety_.walk_abort_tilt_deg) {
        abort();
        d.aborted = true;
    }
    d.returning = mode_ == WalkMode::kReturning;
    return d;
}

WalkDecision WalkSupervisor::advance(const WalkInput& in, WalkDecision d) {
    if (mode_ == WalkMode::kIdle || d.action == WalkAction::kEStop) return d;
    d.walk_ms = static_cast<std::uint32_t>((in.now_us - started_us_) / 1000);
    const auto& soft = experiment_.soft_start;
    if (soft.enabled && mode_ == WalkMode::kWalking && gait_.steps() < soft.zero_stride_steps) {
        if (!soft_stride_overridden_) soft_saved_stride_mm_ = gait_.params().stride_mm;
        soft_stride_overridden_ = true;
        gait_.params().stride_mm = 0.0f;
    }
    gait_.update(d.walk_ms, -d.roll_deg, -d.rate_dps, true);
    if (soft_stride_overridden_ && gait_.steps() >= soft.zero_stride_steps) restoreSoftStride();
    d.soft_active = soft.enabled && mode_ == WalkMode::kWalking && gait_.phase() != Phase::kStopped &&
                    (gait_.steps() == 0 || soft_stride_overridden_);
    // DSP increments steps and enters Push in the same update. Set the stop flag
    // before the next Push-to-Swing transition latches the zero-stride step.
    if (!plan_stop_issued_ && !gait_.stopRequested() && mode_ == WalkMode::kWalking) {
        if (plan_.steps > 0 && gait_.steps() >= plan_.steps)
            end_reason_ = WalkEndReason::kPlanSteps;
        else if (plan_.max_ms > 0 && d.walk_ms >= plan_.max_ms)
            end_reason_ = WalkEndReason::kPlanTime;
        if (end_reason_ == WalkEndReason::kPlanSteps || end_reason_ == WalkEndReason::kPlanTime) {
            gait_.requestStop();
            d.plan_stop = plan_stop_issued_ = true;
        }
    }
    d.command = gait_.limit(std::clamp(in.dt_s, 0.005f, 0.03f));
    if (experiment_.balance.enabled()) {
        const auto& p = experiment_.balance;
        float lean = p.lean_deg;
        if (soft.enabled && soft.lean_ramp_ms > 0) {
            const auto ramp_ms = std::min(soft.lean_ramp_ms, gait_.params().settle_ms);
            if (ramp_ms > 0) lean *= std::min(1.0f, static_cast<float>(d.walk_ms) / static_cast<float>(ramp_ms));
        }
        d.balance = balance_.update(p, d.pitch_deg, in.imu.gyro_rad_s[1] * kRadToDeg,
                                    std::clamp(in.dt_s, 0.005f, 0.03f), d.walk_ms,
                                    gait_.phase(), gait_.stance(), gait_.params().t_land_ms, lean);
        d.command[L_ANKLE_PITCH] += d.balance.ankle_deg[0] * tilt::DEG2RAD;
        d.command[R_ANKLE_PITCH] += d.balance.ankle_deg[1] * tilt::DEG2RAD;
    }
    if (!pose::withinLimits(d.command, d.invalid_joint)) return fault(d, WalkFault::kJointLimit, "joint limit");
    d.phase_changed = gait_.phaseChanged();
    d.action = gait_.phase() == Phase::kStopped && gait_.commandAtTarget() ? WalkAction::kFinished : WalkAction::kWrite;
    if (d.action == WalkAction::kFinished &&
        (d.balance.ankle_deg[0] != 0.0f || d.balance.ankle_deg[1] != 0.0f))
        d.action = WalkAction::kWrite;
    return d;
}

WalkDecision WalkSupervisor::cycle(const WalkInput& in) { return advance(in, prepare(in)); }

}  // namespace tilt::locomotion
