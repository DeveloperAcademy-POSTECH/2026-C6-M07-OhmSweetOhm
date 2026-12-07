#pragma once

#include "estimation/DcmEstimator.h"
#include "gait/SagittalBalance.h"

namespace tilt::locomotion {

struct WalkPlan {
    std::uint16_t steps = 0;     // 0 keeps walking until stopped.
    float stride_mm = -1.0f;     // Negative values keep the current stride.
    std::uint32_t max_ms = 0;    // 0 disables the elapsed time guard.
};
enum class WalkEndReason : std::uint8_t { kNone, kPlanSteps, kPlanTime, kStopRequest, kAbort, kFault };

struct WalkSafetyConfig {
    float emergency_tilt_rad = 60.0f * tilt::DEG2RAD;
    float walk_abort_tilt_deg = 25.0f;
    std::uint32_t gap_abort_ms = 50;
    float stride_max_mm = 30.0f;
};
enum class WalkMode { kIdle, kWalking, kReturning };
enum class StopRequest { kIgnored, kRequested, kAborted };
enum class WalkAction { kNone, kWrite, kEStop, kFinished };
enum class WalkFault { kNone, kGap, kImuInvalid, kTilt, kJointLimit };
struct WalkInput {
    std::int64_t now_us = 0;
    float dt_s = 0.01f;
    std::uint32_t dt_ms = 10;
    estimation::ImuSample imu;
    std::uint32_t imu_consec_fail = 0;
    std::int64_t imu_last_ok_us = 0;
};
struct RunStats {
    float max_abs_roll = 0, max_abs_pitch = 0;
    std::uint32_t write_errors = 0;
};
struct WalkDecision {
    WalkAction action = WalkAction::kNone;
    WalkFault fault = WalkFault::kNone;
    pose::JointArray command{};
    char reason[128]{};
    int invalid_joint = -1;
    bool aborted = false, phase_changed = false;
    bool returning = false, plan_stop = false;
    std::uint32_t walk_ms = 0;
    float roll_deg = 0, rate_dps = 0, pitch_deg = 0;
    SagittalBalanceOutput balance;
    bool soft_active = false;
};

// Pure caller-clocked logic. No ESP-IDF, tasks or hardware calls.
class WalkSupervisor {
public:
    explicit WalkSupervisor(const WalkSafetyConfig& safety = {}) : safety_(safety) {}
    void start(std::int64_t now_us);
    void start(std::int64_t now_us, const WalkPlan& plan, float standing_pitch_rad = 0.0f);
    StopRequest requestStop();
    StopRequest requestGracefulStop();
    WalkDecision cycle(const WalkInput& input);
    // Staged cycle preserves the original safety-before-encoder-read ordering.
    // prepare() checks the input; after a successful check the adapter reads
    // encoders and then calls advance() with the post-read timestamp.
    WalkDecision prepare(const WalkInput& input);
    WalkDecision advance(const WalkInput& input, WalkDecision decision);
    // kFinished still carries the last command: finish only after writing it.
    void finish();
    void emergencyStop();
    WalkExperimentConfig& experiment() { return experiment_; }
    const WalkExperimentConfig& experiment() const { return experiment_; }
    float& requestedStrideMm() {
        return soft_stride_overridden_ ? soft_saved_stride_mm_ : gait_.params().stride_mm;
    }
    const WalkPlan& plan() const { return plan_; }
    WalkEndReason endReason() const { return end_reason_; }
    void recordWriteError() { ++run_.write_errors; }
    WalkMode mode() const { return mode_; }
    const RunStats& runStats() const { return run_; }
    RockingStepper& stepper() { return gait_; }
    const RockingStepper& stepper() const { return gait_; }
    const WalkSafetyConfig& safety() const { return safety_; }
    std::int64_t startedUs() const { return started_us_; }
private:
    WalkDecision fault(WalkDecision decision, WalkFault reason, const char* text);
    void restoreStride();
    void restoreSoftStride();
    void abort();
    WalkSafetyConfig safety_;
    WalkPlan plan_{};
    WalkEndReason end_reason_ = WalkEndReason::kNone;
    bool plan_stop_issued_ = false, stride_overridden_ = false;
    float saved_stride_mm_ = 0.0f;
    RockingStepper gait_;
    WalkExperimentConfig experiment_;
    SagittalBalance balance_;
    bool soft_stride_overridden_ = false;
    float soft_saved_stride_mm_ = 0.0f;
    WalkMode mode_ = WalkMode::kIdle;
    RunStats run_;
    std::int64_t started_us_ = 0;
};

}  // namespace tilt::locomotion
