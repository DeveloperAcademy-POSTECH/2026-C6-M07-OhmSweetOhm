#pragma once

#include "diagnostics/ImuReadStats.h"
#include "locomotion/WalkSupervisor.h"
#include "runtime/LowerBodyRuntime.h"

namespace tilt::locomotion {

enum class StartResult { kStarted, kNotStanding, kCalibrating, kMappingUnchecked, kImuUnavailable, kControllerRejected };
enum class ImuEditResult { kOk, kNotStationary, kCalibrating, kUnavailable, kInvalid, kInvalidAxis };
struct StopReport {
    bool stopped = false;
    esp_err_t torque_off = ESP_OK;
    char reason[128]{};
};
struct ArmReport {
    runtime::ArmResult armed;
    actuator::AccelerationLimitResult acceleration;
    StopReport stop;
};
struct CycleReport {
    WalkMode mode = WalkMode::kIdle;
    Phase phase = Phase::kIdle;
    Leg stance = Leg::kLeft;
    std::uint32_t steps = 0;
    float push = 0, peak = 0, last_peak = 0;
    WalkDecision walk;
    actuator::JointReadback measured;
    std::uint32_t valid_mask = 0;
    bool walking = false, wrote = false, finished = false, skip_monitor = false;
    float duration_s = 0;
    RunStats run;
    StopReport stop;
    esp_err_t write_error = ESP_OK;
    diagnostics::ControlCycleSample idle;
    imu::CalibrationResult calibration;
};

// Call all methods (and the borrowed LowerBodyRuntime) from ONE control task.
// Owns no UART, I2C bus, console device or scheduler. The runtime must outlive it.
// Constructing this adapter does not configure or initialize the existing runtime.
class LocomotionRuntime {
public:
    using Clock = std::int64_t (*)();
    explicit LocomotionRuntime(runtime::LowerBodyRuntime& runtime,
                               const WalkSafetyConfig& safety = {},
                               bool require_imu_check_each_boot = true, Clock clock = nullptr);
    static runtime::ControllerConfig defaultControllerConfig();
    ArmReport armWithServoProfile();
    bool beginStanding(bool allow_outside_start = false);
    StartResult startWalk();
    StartResult startWalk(const WalkPlan& plan);
    StopRequest requestStop() { return supervisor_.requestStop(); }
    StopRequest requestGracefulStop() { return supervisor_.requestGracefulStop(); }
    StopReport eStop(const char* reason);
    ImuEditResult stationaryForImuEdit() const;
    ImuEditResult flipAxis(int axis);
    ImuEditResult swapXY();
    ImuEditResult startLevelCalibration();
    void cancelLevelCalibration();
    ImuEditResult confirmMapping();
    CycleReport cycle(std::uint32_t dt_ms);
    CycleReport cycleImuOnly(std::uint32_t dt_ms);
    // Call at the task release, before input handling (same timing as sim2real).
    void observeLoop(std::int64_t dt_us) { stats_.observeLoop(dt_us); }
    static bool standPoseConsistent(int joint, float tolerance_rad = 1e-3f);
    void invalidateMappingCheck() { checked_this_boot_ = false; }
    bool mappingCheckedThisBoot() const { return checked_this_boot_; }
    bool calibrating() const { return calibrating_; }
    WalkMode mode() const { return supervisor_.mode(); }
    WalkSupervisor& supervisor() { return supervisor_; }
    const WalkSupervisor& supervisor() const { return supervisor_; }
    runtime::LowerBodyRuntime& runtime() { return runtime_; }
    const runtime::LowerBodyRuntime& runtime() const { return runtime_; }
    diagnostics::ImuReadStats& imuStats() { return stats_; }
    const diagnostics::ImuReadStats& imuStats() const { return stats_; }
    std::int64_t nowUs() const;
private:
    void observeImuRead();
    runtime::LowerBodyRuntime& runtime_;
    WalkSupervisor supervisor_;
    diagnostics::ImuReadStats stats_;
    bool require_imu_check_, checked_this_boot_ = false, calibrating_ = false;
    Clock clock_;
};

}  // namespace tilt::locomotion
