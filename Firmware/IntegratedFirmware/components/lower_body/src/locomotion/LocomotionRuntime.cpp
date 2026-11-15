#include "locomotion/LocomotionRuntime.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include "esp_timer.h"

namespace tilt::locomotion {
using runtime::ControllerState;

LocomotionRuntime::LocomotionRuntime(runtime::LowerBodyRuntime& runtime, const WalkSafetyConfig& safety,
                                   bool require_check, Clock clock)
    : runtime_(runtime), supervisor_(safety), require_imu_check_(require_check), clock_(clock) {}

std::int64_t LocomotionRuntime::nowUs() const { return clock_ ? clock_() : esp_timer_get_time(); }

runtime::ControllerConfig LocomotionRuntime::defaultControllerConfig() {
    runtime::ControllerConfig config;
    config.gait.reverse_pitch = true;
    config.emergency_tilt_rad = 60.0f * tilt::DEG2RAD;
    return config;
}

ArmReport LocomotionRuntime::armWithServoProfile() {
    ArmReport report;
    if (calibrating_ || mode() != WalkMode::kIdle) return report;
    report.armed = runtime_.arm();
    if (report.armed.error != ESP_OK) return report;
    report.acceleration = runtime_.setAccelerationLimit(0, 0);
    if (report.acceleration.error != ESP_OK)
        report.stop = eStop("acceleration setup failed (servo would keep the 50 cap)");
    return report;
}

bool LocomotionRuntime::beginStanding(bool allow_outside_start) {
    return !calibrating_ && mode() == WalkMode::kIdle && runtime_.beginStanding(allow_outside_start);
}

StartResult LocomotionRuntime::startWalk() {
    return startWalk(WalkPlan{});
}

StartResult LocomotionRuntime::startWalk(const WalkPlan& plan) {
    if (mode() != WalkMode::kIdle || runtime_.controller().state() != ControllerState::kStanding) return StartResult::kNotStanding;
    if (calibrating_) return StartResult::kCalibrating;
    if (require_imu_check_ && !checked_this_boot_) return StartResult::kMappingUnchecked;
    if (!runtime_.imuAvailable() || !runtime_.imuProcessor().sample().valid || !runtime_.imuProcessor().mounting().verified)
        return StartResult::kImuUnavailable;
    if (!runtime_.controller().beginDiagnostic()) return StartResult::kControllerRejected;
    supervisor_.start(nowUs(), plan, runtime_.imuProcessor().sample().pitch_rad);
    runtime_.controller().diagnosticTarget(supervisor_.stepper().command());
    return StartResult::kStarted;
}

StopReport LocomotionRuntime::eStop(const char* reason) {
    supervisor_.emergencyStop();
    StopReport report;
    report.stopped = true;
    std::snprintf(report.reason, sizeof(report.reason), "%s", reason);
    report.torque_off = runtime_.disarm();
    return report;
}

ImuEditResult LocomotionRuntime::stationaryForImuEdit() const {
    const auto state = runtime_.controller().state();
    if (mode() != WalkMode::kIdle || (state != ControllerState::kUnarmed &&
        state != ControllerState::kArmedHold && state != ControllerState::kStanding)) return ImuEditResult::kNotStationary;
    return calibrating_ ? ImuEditResult::kCalibrating : ImuEditResult::kOk;
}
ImuEditResult LocomotionRuntime::flipAxis(int axis) {
    const auto result = stationaryForImuEdit();
    if (result != ImuEditResult::kOk) return result;
    if (axis < 0 || axis >= 3) return ImuEditResult::kInvalidAxis;
    runtime_.imuProcessor().flipAxis(axis); checked_this_boot_ = false;
    return ImuEditResult::kOk;
}
ImuEditResult LocomotionRuntime::swapXY() {
    const auto result = stationaryForImuEdit();
    if (result != ImuEditResult::kOk) return result;
    runtime_.imuProcessor().swapXY(); checked_this_boot_ = false;
    return ImuEditResult::kOk;
}
ImuEditResult LocomotionRuntime::startLevelCalibration() {
    const auto result = stationaryForImuEdit();
    if (result != ImuEditResult::kOk) return result;
    if (!runtime_.imuAvailable()) return ImuEditResult::kUnavailable;
    checked_this_boot_ = false; calibrating_ = true;
    runtime_.imuProcessor().startLevelCalibration();
    return ImuEditResult::kOk;
}
void LocomotionRuntime::cancelLevelCalibration() {
    runtime_.imuProcessor().cancelLevelCalibration();
    calibrating_ = false;
}
ImuEditResult LocomotionRuntime::confirmMapping() {
    const auto result = stationaryForImuEdit();
    if (result != ImuEditResult::kOk) return result;
    if (!runtime_.imuAvailable() || !runtime_.imuProcessor().sample().valid) return ImuEditResult::kInvalid;
    runtime_.imuProcessor().confirmMapping(); checked_this_boot_ = true;
    return ImuEditResult::kOk;
}
void LocomotionRuntime::observeImuRead() {
    const auto& r = runtime_.imuReadObservation();
    stats_.observe(r.attempted, r.succeeded, r.read_us, r.finished_us);
}
bool LocomotionRuntime::standPoseConsistent(int joint, float tolerance) {
    if (joint < 0 || joint >= NUM_JOINTS) return false;
    return std::fabs(standPose()[joint] - dcm_gait::standPose(true)[joint]) <= tolerance;
}

CycleReport LocomotionRuntime::cycle(std::uint32_t dt_ms) {
    CycleReport report;
    report.walking = mode() != WalkMode::kIdle;
    if (report.walking) {
        WalkInput input;
        input.dt_ms = dt_ms; input.dt_s = dt_ms / 1000.0f;
        if (dt_ms > supervisor_.safety().gap_abort_ms) {
            report.walk = supervisor_.prepare(input);
            report.stop = eStop(report.walk.reason);
            report.skip_monitor = true;
        } else {
            runtime_.updateImu(input.dt_s);
            observeImuRead();
            input.imu = runtime_.imuProcessor().sample();
            input.imu_consec_fail = stats_.consec_fail;
            input.imu_last_ok_us = runtime_.imuReadObservation().last_success_us;
            // Only invalid IMU needs this timestamp before the encoder read.
            if (!input.imu.valid) input.now_us = nowUs();
            report.walk = supervisor_.prepare(input);
            if (report.walk.action != WalkAction::kEStop) {
                report.measured = runtime_.readPositions();  // logging only
                input.now_us = nowUs();
                report.walk = supervisor_.advance(input, report.walk);
            }
            if (report.walk.action == WalkAction::kEStop) report.stop = eStop(report.walk.reason);
            else {
                runtime_.controller().diagnosticTarget(report.walk.command);
                int invalid = -1;
                report.write_error = runtime_.writePositions(report.walk.command, {}, &invalid);
                if (report.write_error != ESP_OK) {
                    supervisor_.recordWriteError();
                    report.stop = eStop("servo write failed");
                } else {
                    report.wrote = true;
                    if (report.walk.action == WalkAction::kFinished) {
                        runtime_.controller().finishDiagnostic();
                        supervisor_.finish(); report.finished = true;
                        report.duration_s = float(nowUs() - supervisor_.startedUs()) / 1e6f;
                    }
                }
            }
        }
        for (int j = 0; j < NUM_JOINTS; ++j)
            if (report.measured.error[j] == ESP_OK) report.valid_mask |= 1u << j;
    } else {
        report.idle = runtime_.step(std::max<std::uint32_t>(1, dt_ms));
        observeImuRead();
        report.calibration = runtime_.lastCalibration();
        if (report.calibration.completed) calibrating_ = false;
    }
    const auto& gait = supervisor_.stepper();
    report.mode = mode(); report.phase = gait.phase(); report.stance = gait.stance();
    report.steps = gait.steps(); report.push = gait.pushNow(); report.peak = gait.peak(); report.last_peak = gait.lastPeak();
    report.run = supervisor_.runStats();
    return report;
}

CycleReport LocomotionRuntime::cycleImuOnly(std::uint32_t dt_ms) {
    CycleReport report;
    report.calibration = runtime_.updateImu(dt_ms / 1000.0f);
    observeImuRead();
    if (report.calibration.completed) calibrating_ = false;
    return report;
}

}  // namespace tilt::locomotion
