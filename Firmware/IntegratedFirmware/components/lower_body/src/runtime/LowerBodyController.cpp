#include "runtime/LowerBodyController.h"
#include <algorithm>
#include <cmath>

namespace tilt::runtime {
namespace gait = dcm_gait;
LowerBodyController::LowerBodyController(const ControllerConfig& config)
    : config_(config), gait_(config.gait), feedback_(config.feedback),
      walk_(config.walk, config.gait.reverse_pitch) { configure(config); }
void LowerBodyController::configure(const ControllerConfig& config) {
    config_ = config;
    state_ = ControllerState::kUnarmed;
    gait_ = gait::DcmStepping(config.gait);
    feedback_ = gait::GaitFeedback(config.feedback);
    walk_ = gait::WalkStride(config.walk, config.gait.reverse_pitch);
    command_ = output_ = measured_ = gait::standPose(config.gait.reverse_pitch);
    readback_ = true; readback_changed_ = false;
    read_failures_ = read_failure_elapsed_ms_ = 0;
    stop_pending_ = single_lift_ = fade_trim_ = false;
    stand_blend_ = 1.0f;
    stand_.cancel();
    configureEstimator();
}
void LowerBodyController::configureEstimator() {
    auto config = estimator_.config();
    config.joint_lag_s = readback_ ? 0.0f : 0.03f;
    estimator_.setConfig(config);
}
void LowerBodyController::onArmed(const JointArray& measured) {
    command_ = output_ = measured_ = measured;
    estimator_.reset(measured.data());
    state_ = ControllerState::kArmedHold;
}
void LowerBodyController::restoreStride() {
    if (stop_pending_) walk_.params().stride_target_mm = saved_stride_;
    stop_pending_ = false;
}
void LowerBodyController::emergencyStop() {
    gait_.stop(); stand_.cancel(); restoreStride(); walk_.reset();
    state_ = ControllerState::kUnarmed;
}
bool LowerBodyController::beginStand(bool allow_outside_start) {
    if (!active() || config_.stand_transition_ms == 0) return false;
    const auto target = gait::standPose(config_.gait.reverse_pitch);
    int invalid_joint = -1;
    if (!pose::withinLimits(target, invalid_joint)) return false;
    stand_joint_range_.reset();
    if (allow_outside_start && state_ == ControllerState::kArmedHold &&
        !pose::withinLimits(command_, invalid_joint))
        stand_joint_range_ = pose::StandJointRange{command_, target};
    if (state_ == ControllerState::kStepping) gait_.stop();
    fade_trim_ = state_ == ControllerState::kArmedHold;
    stand_.begin(command_, target, config_.stand_transition_ms);
    state_ = ControllerState::kMovingToStand;
    return true;
}
bool LowerBodyController::applyFeedbackParams() {
    if (!liftSettingsFit(config_.gait, config_.feedback)) {
        config_.feedback = feedback_.params(); return false;
    }
    auto params = config_.feedback;
    if (single_lift_) params.ramp_steps = 0;
    feedback_.setParams(params);
    return true;
}
bool LowerBodyController::startStepping(gait::Mode mode, std::uint32_t steps,
    gait::Side first, bool imu_available, bool imu_verified) {
    if (state_ != ControllerState::kStanding || !imu_available ||
        (mode == gait::Mode::kDcm && !imu_verified) ||
        !liftSettingsFit(config_.gait, config_.feedback)) return false;
    auto params = config_.gait;
    params.mode = mode; params.first_swing = first;
    if (mode != gait::Mode::kDcm) params.auto_first_swing = false;
    if (steps > 0) params.max_steps = steps;
    gait_.setParams(params);
    single_lift_ = steps == 1;
    stop_pending_ = false;
    walk_.reset(); applyFeedbackParams(); feedback_.beginRun();
    gait_.start(&estimator_.state());
    state_ = ControllerState::kStepping;
    return true;
}
bool LowerBodyController::requestStop() {
    if (state_ != ControllerState::kStepping) return false;
    if (!stop_pending_ && (walk_.params().path == gait::WalkPath::kFootSpace ||
                           std::fabs(walk_.stride_mm()) > 0.5f)) {
        saved_stride_ = walk_.params().stride_target_mm;
        walk_.params().stride_target_mm = 0; stop_pending_ = true; return true;
    }
    stopSteppingNow(); return false;
}
void LowerBodyController::stopSteppingNow() {
    if (state_ != ControllerState::kStepping) return;
    gait_.stop(); command_ = gait_.command().position_rad;
    state_ = ControllerState::kStanding;
    restoreStride(); walk_.reset();
}
void LowerBodyController::nudgeStride(float mm) {
    float& target = stop_pending_ ? saved_stride_ : walk_.params().stride_target_mm;
    target = std::clamp(target + mm, -walk_.params().stride_max_mm, walk_.params().stride_max_mm);
}
bool LowerBodyController::beginDiagnostic() {
    if (state_ != ControllerState::kStanding) return false;
    state_ = ControllerState::kStepTest; return true;
}
void LowerBodyController::diagnosticTarget(const JointArray& q) {
    if (state_ == ControllerState::kStepTest) command_ = q;
}
void LowerBodyController::finishDiagnostic() {
    if (state_ != ControllerState::kStepTest) return;
    state_ = ControllerState::kStanding;
    command_ = gait::standPose(config_.gait.reverse_pitch);
}
void LowerBodyController::setReadback(bool enabled) {
    readback_ = enabled; read_failure_elapsed_ms_ = 0; configureEstimator();
}
void LowerBodyController::observe(const JointArray& measured, std::uint32_t valid_mask,
                                   std::uint32_t dt_ms) {
    bool complete = true;
    for (int j = 0; j < NUM_JOINTS; ++j) {
        const bool valid = (valid_mask & (1u << j)) && std::isfinite(measured[j]);
        measured_[j] = valid ? measured[j] : output_[j];
        complete &= valid;
    }
    if (!readback_ || !active()) return;
    if (complete) read_failure_elapsed_ms_ = 0;
    else {
        ++read_failures_;
        read_failure_elapsed_ms_ += std::min(dt_ms, UINT32_MAX - read_failure_elapsed_ms_);
        if (read_failure_elapsed_ms_ >= config_.read_failure_ms) {
            readback_ = false; readback_changed_ = true; configureEstimator();
        }
    }
}
ControllerEvents LowerBodyController::step(const estimation::ImuSample& imu,
    std::uint32_t dt_ms, bool estimator_monitor) {
    ControllerEvents events;
    events.readback_disabled = readback_changed_; readback_changed_ = false;
    if (dt_ms == 0) return events;
    const float dt = dt_ms / 1000.0f;
    if (active() && imu.valid) {
        const float tilt = std::max(std::fabs(imu.roll_rad), std::fabs(imu.pitch_rad));
        if (tilt > config_.emergency_tilt_rad) {
            emergencyStop(); events.fault = ControlFault::kTilt; return events;
        }
        if (state_ == ControllerState::kStepping && tilt > config_.gait_stop_tilt_rad) {
            gait_.stop(gait::StopReason::kTilt); feedback_.revertToLastGood();
            command_ = gait_.command().position_rad;
            state_ = ControllerState::kStanding;
            events.tilt_stop = events.run_stopped = true;
        }
    }
    if (!active()) {
        if (estimator_monitor) estimator_.update(measured_.data(), imu, estimation::Support::kDouble, dt);
        return events;
    }
    const auto support = state_ == ControllerState::kStepping ? gait_.command().support : estimation::Support::kDouble;
    estimator_.update(readback_ ? measured_.data() : output_.data(), imu, support, dt);
    const bool standing_from_outside = standJointRange() != nullptr;
    if (state_ == ControllerState::kMovingToStand) {
        const auto sample = stand_.advance(dt_ms);
        stand_blend_ = fade_trim_ ? sample.blend : 1.0f;
        command_ = standing_from_outside && sample.complete ? stand_joint_range_->target : sample.position_rad;
        if (sample.complete) { state_ = ControllerState::kStanding; events.stand_reached = true; }
    } else if (state_ == ControllerState::kStepping) {
        gait_.setLiftHint(feedback_.liftHint(gait_.command()));
        const auto& g = gait_.update(estimator_.state(), dt_ms);
        command_ = g.position_rad; events.phase_changed = g.phase_changed;
        if (!g.running) { events.run_stopped = true; state_ = ControllerState::kStanding; }
    }
    const bool stepping = state_ == ControllerState::kStepping;
    const auto& g = gait_.command();
    feedback_.update(g, stepping, imu.roll_rad, imu.pitch_rad, imu.gyro_rad_s[0], imu.gyro_rad_s[1], dt);
    output_ = command_;
    const float lift = gait_.params().lift_deg;
    if (stepping) {
        const auto& params = gait_.params();
        const bool foot_space = walk_.params().path == gait::WalkPath::kFootSpace;
        const bool vertical_single_lift = foot_space && single_lift_ &&
            params.mode == gait::Mode::kOpenLoop && params.lift_mode == gait::LiftMode::kVertical;
        if (!vertical_single_lift) {
            feedback_.apply(output_, g, gait::FeedbackContext::kStepping, lift, 1.0f,
                            params.lift_mode, params.reverse_pitch);
        }
        walk_.update(g, params, dt_ms);
        if (foot_space) {
            auto posture = gait::standPose(config_.gait.reverse_pitch);
            const auto& fb = feedback_.state();
            for (int leg = 0; leg < 2; ++leg) {
                posture[leg * NUM_LEG_JOINTS] += (fb.applied_roll_deg + fb.damp_roll_deg) * DEG2RAD;
                posture[leg * NUM_LEG_JOINTS + 1] += (fb.applied_pitch_deg + fb.damp_pitch_deg) * DEG2RAD;
            }
            bool reachable;
            if (vertical_single_lift) {
                output_ = posture;
                const float lift_rad = (lift + feedback_.extraLiftDeg(g, lift)) * DEG2RAD;
                reachable = walk_.applyVerticalLift(output_, g.swing, lift_rad, g.lift_scale);
            } else {
                reachable = walk_.applyFootSpace(output_, posture);
            }
            if (!reachable) {
                events.fault = ControlFault::kFootSpace; emergencyStop(); return events;
            }
        } else walk_.apply(output_);
    } else if (!standing_from_outside &&
               (state_ == ControllerState::kStanding || state_ == ControllerState::kMovingToStand)) {
        // Keep the out-of-range transition on the measured-to-STAND trajectory.
        feedback_.apply(output_, g, gait::FeedbackContext::kStand, lift,
                        state_ == ControllerState::kMovingToStand ? stand_blend_ : 1.0f);
    }
    if (!stepping) { walk_.reset(); restoreStride(); }
    events.feedback_cycle = stepping && feedback_.state().cycle_done;
    if (stepping && stop_pending_ && std::fabs(walk_.stride_mm()) < 0.3f &&
        g.phase == gait::Phase::kDouble &&
        (walk_.params().path != gait::WalkPath::kFootSpace ||
         (g.phase_ms >= gait_.params().lift_fall_ms &&
          std::fabs(walk_.foot_x_mm(0)) < 0.1f && std::fabs(walk_.foot_x_mm(1)) < 0.1f))) {
        stopSteppingNow(); events.run_stopped = true;
    }
    if (!pose::withinLimits(output_, events.invalid_joint, standJointRange())) {
        events.fault = ControlFault::kJointLimit; emergencyStop();
    }
    return events;
}
}  // namespace tilt::runtime
