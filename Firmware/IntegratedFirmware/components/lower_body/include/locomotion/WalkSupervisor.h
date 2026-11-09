#pragma once

#include "estimation/DcmEstimator.h"
#include "locomotion/RockingStepper.h"

namespace tilt::locomotion {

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
    bool returning = false;
    std::uint32_t walk_ms = 0;
    float roll_deg = 0, rate_dps = 0, pitch_deg = 0;
};

// Pure caller-clocked logic. No ESP-IDF, tasks or hardware calls.
class WalkSupervisor {
public:
    explicit WalkSupervisor(const WalkSafetyConfig& safety = {}) : safety_(safety) {}
    void start(std::int64_t now_us);
    StopRequest requestStop();
    WalkDecision cycle(const WalkInput& input);
    // Staged cycle preserves the original safety-before-encoder-read ordering.
    // prepare() checks the input; after a successful check the adapter reads
    // encoders and then calls advance() with the post-read timestamp.
    WalkDecision prepare(const WalkInput& input);
    WalkDecision advance(const WalkInput& input, WalkDecision decision);
    // kFinished still carries the last command: finish only after writing it.
    void finish() { mode_ = WalkMode::kIdle; }
    void emergencyStop() { mode_ = WalkMode::kIdle; }
    void recordWriteError() { ++run_.write_errors; }
    WalkMode mode() const { return mode_; }
    const RunStats& runStats() const { return run_; }
    RockingStepper& stepper() { return gait_; }
    const RockingStepper& stepper() const { return gait_; }
    const WalkSafetyConfig& safety() const { return safety_; }
    std::int64_t startedUs() const { return started_us_; }
private:
    WalkDecision fault(WalkDecision decision, WalkFault reason, const char* text);
    WalkSafetyConfig safety_;
    RockingStepper gait_;
    WalkMode mode_ = WalkMode::kIdle;
    RunStats run_;
    std::int64_t started_us_ = 0;
};

}  // namespace tilt::locomotion
