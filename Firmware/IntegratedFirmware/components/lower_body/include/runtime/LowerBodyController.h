#pragma once
#include <optional>
#include "gait/DcmStepping.h"
#include "gait/GaitFeedback.h"
#include "gait/WalkStride.h"
#include "pose/JointTransition.h"

namespace tilt::runtime {
using JointArray = pose::JointArray;
enum class ControllerState { kUnarmed, kArmedHold, kMovingToStand, kStanding, kStepping, kStepTest };
enum class ControlFault { kNone, kTilt, kFootSpace, kJointLimit, kTimingGap };
struct ControllerConfig {
    dcm_gait::Params gait;
    dcm_gait::FeedbackParams feedback;
    dcm_gait::WalkParams walk;
    std::uint32_t stand_transition_ms = 2000;
    std::uint32_t read_failure_ms = 50;
    float emergency_tilt_rad = 60 * DEG2RAD;
    float gait_stop_tilt_rad = 20 * DEG2RAD;
};
struct ControllerEvents {
    bool stand_reached = false, phase_changed = false, run_stopped = false;
    bool readback_disabled = false, feedback_cycle = false, tilt_stop = false;
    ControlFault fault = ControlFault::kNone;
    int invalid_joint = -1;
};
inline bool poseFits(const dcm_gait::JointArray& q, float roll_margin_deg,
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
inline bool liftSettingsFit(const dcm_gait::Params& p, const dcm_gait::FeedbackParams& fb) {
    const float extra = fb.amp_enabled ? fb.amp_max_deg : 0.0f;
    const float roll_margin = (fb.trim_enabled ? fb.roll_trim_max_deg : 0.0f) +
                             (fb.damp_enabled ? fb.damp_max_deg : 0.0f);
    const float pitch_margin = (fb.trim_enabled && fb.pitch_trim_enabled ?
                               fb.pitch_trim_max_deg : 0.0f) +
                              (fb.damp_enabled ? fb.damp_max_deg : 0.0f);
    if (!std::isfinite(p.lift_deg) || p.lift_deg < extra) return false;
    const auto stand = dcm_gait::standPose(p.reverse_pitch);
    if (!poseFits(stand, roll_margin, pitch_margin)) return false;
    for (const auto side : {dcm_gait::Side::kLeft, dcm_gait::Side::kRight}) {
        auto q = stand;
        dcm_gait::addLift(q, side, (p.lift_deg + extra) * tilt::DEG2RAD,
                      p.lift_mode, p.reverse_pitch);
        if (!poseFits(q, roll_margin, pitch_margin)) return false;
    }
    return true;
}

// Pure, caller-clocked controller. No scheduler, UART, USB or ESP-IDF dependency.
class LowerBodyController {
public:
    explicit LowerBodyController(const ControllerConfig& config = {});
    void configure(const ControllerConfig& config);
    void onArmed(const JointArray& measured);
    void emergencyStop();
    bool beginStand(bool allow_outside_start = false);
    const pose::StandJointRange* standJointRange() const {
        return state_ == ControllerState::kMovingToStand && stand_joint_range_ ? &*stand_joint_range_ : nullptr;
    }
    bool startStepping(dcm_gait::Mode mode, std::uint32_t steps,
                       dcm_gait::Side first, bool imu_available, bool imu_verified);
    bool requestStop();  // true while ramping stride to zero; second request stops now.
    void stopSteppingNow();
    void nudgeStride(float mm);
    bool beginDiagnostic();
    void diagnosticTarget(const JointArray& q);
    void finishDiagnostic();
    void setReadback(bool enabled);
    // Failed axes use the previous commanded target for legacy estimation only.
    // Raw validity is preserved by the runtime in the independent measurement record.
    void observe(const JointArray& measured, std::uint32_t valid_mask, std::uint32_t dt_ms);
    ControllerEvents step(const estimation::ImuSample& imu, std::uint32_t dt_ms,
                          bool estimator_monitor = false);
    bool applyFeedbackParams();
    bool active() const { return state_ != ControllerState::kUnarmed; }
    ControllerState state() const { return state_; }
    const JointArray& command() const { return command_; }
    const JointArray& output() const { return output_; }
    const JointArray& measured() const { return measured_; }
    bool readbackEnabled() const { return readback_; }
    std::uint32_t readFailures() const { return read_failures_; }
    bool stopPending() const { return stop_pending_; }
    float strideTarget() const { return stop_pending_ ? saved_stride_ : walk_.params().stride_target_mm; }
    const ControllerConfig& config() const { return config_; }
    dcm_gait::Params& params() { return config_.gait; }
    dcm_gait::FeedbackParams& feedbackParams() { return config_.feedback; }
    dcm_gait::DcmStepping& gait() { return gait_; }
    dcm_gait::GaitFeedback& feedback() { return feedback_; }
    dcm_gait::WalkStride& walk() { return walk_; }
    const estimation::DcmEstimator& estimator() const { return estimator_; }
private:
    void configureEstimator();
    void restoreStride();
    ControllerConfig config_;
    ControllerState state_ = ControllerState::kUnarmed;
    dcm_gait::DcmStepping gait_;
    dcm_gait::GaitFeedback feedback_;
    dcm_gait::WalkStride walk_;
    estimation::DcmEstimator estimator_;
    pose::JointTransition stand_;
    std::optional<pose::StandJointRange> stand_joint_range_;
    JointArray command_{}, output_{}, measured_{};
    bool readback_ = true, readback_changed_ = false;
    std::uint32_t read_failures_ = 0, read_failure_elapsed_ms_ = 0;
    bool single_lift_ = false, stop_pending_ = false, fade_trim_ = false;
    float saved_stride_ = 0.0f, stand_blend_ = 1.0f;
};
}  // namespace tilt::runtime
