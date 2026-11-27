#include "runtime/LowerBodyRuntime.h"

#include <algorithm>
#include <cmath>
#include <limits>

#include "esp_timer.h"

namespace tilt::runtime {

LowerBodyRuntime::LowerBodyRuntime(const imu::Mounting& mounting,
                                   const sts3215::BusConfig& bus_config)
    : bus_(bus_config), joints_(bus_), imu_(mounting) {}

StartupResult LowerBodyRuntime::initialize(bool initialize_imu, i2c_master_bus_t* imu_bus,
                                          bool imu_on_servo_error) {
    StartupResult result;
    if (state_ == HardwareState::kArmed) return result;
    imu_available_ = false;
    last_imu_us_ = 0;
    last_imu_raw_ = {};
    imu_read_ = {};
    imu_.reset();
    controller_.emergencyStop();
    stand_.cancel();
    result.bus_error = bus_.initialize();
    if (result.bus_error != ESP_OK) {
        result.error = result.bus_error;
        state_ = HardwareState::kFault;
    } else {
        result.joints = joints_.probe();
        // Always request torque-off, including when one or more probes failed.
        result.torque_off_error = joints_.setTorque(false);
        const int failed = result.joints.firstFailedJoint();
        result.error = failed >= 0 ? result.joints.error[failed] : result.torque_off_error;
        if (result.error == ESP_OK) {
            result.error = restoreP();
            joints_.cacheVelocityPhases();
        }
        state_ = result.error == ESP_OK ? HardwareState::kDisarmed : HardwareState::kFault;
    }
    if (initialize_imu && (result.error == ESP_OK || imu_on_servo_error)) imu_available_ = imu_init(imu_bus);
    result.imu_available = imu_available_;
    return result;
}

ArmResult LowerBodyRuntime::arm(const actuator::JointMotionOptions& motion,
                                const actuator::JointReadOptions& read) {
    ArmResult result;
    if (state_ != HardwareState::kDisarmed) return result;
    result.stage = ArmStage::kReadPositions;
    result.measured = io_path_ == IoPath::kModern ? joints_.readState() : joints_.readPositions(read);
    result.failed_joint = result.measured.firstFailedJoint();
    if (result.failed_joint >= 0) {
        result.error = result.measured.error[result.failed_joint];
        return result;
    }
    result.stage = ArmStage::kHoldMeasured;
    result.error = io_path_ == IoPath::kModern ? joints_.holdMeasuredPositionOnly(result.measured)
                                                : joints_.holdMeasured(result.measured, motion);
    if (result.error == ESP_OK && soft_start_.enabled) {
        result.stage = ArmStage::kSoftStart;
        // Read every original P and lock before changing any servo.
        for (int j = 0; j < NUM_JOINTS && result.error == ESP_OK; ++j) {
            if (!jointPresent(j)) continue;
            std::uint8_t lock = 0, status = 0;
            result.error = joints_.readRegister(j, 55, &lock, 1, &status);
            if (result.error == ESP_OK && (lock != 1 || status != 0)) result.error = ESP_ERR_INVALID_STATE;
            if (result.error == ESP_OK) result.error = joints_.readRegister(j, 21, &original_p_[j], 1, &status);
            if (result.error == ESP_OK && status != 0) result.error = ESP_ERR_INVALID_RESPONSE;
            if (result.error != ESP_OK) result.failed_joint = j;
        }
        for (int j = 0; j < NUM_JOINTS && result.error == ESP_OK; ++j) {
            if (!jointPresent(j)) continue;
            restore_p_[j] = true; // A failed confirmation may still have applied P.
            result.error = joints_.writeVolatile(j, 21, soft_start_.p);
            if (result.error != ESP_OK) result.failed_joint = j;
        }
    }
    if (result.error == ESP_OK) {
        result.stage = ArmStage::kEnableTorque;
        result.error = joints_.setTorque(true);
    }
    if (result.error != ESP_OK) {
        result.cleanup_error = disarm();
        state_ = HardwareState::kFault;
        return result;
    }
    state_ = HardwareState::kArmed;
    controller_.onArmed(result.measured.position_rad);
    stand_.cancel();
    return result;
}

esp_err_t LowerBodyRuntime::disarm() {
    controller_.emergencyStop();
    if (state_ == HardwareState::kUninitialized) return ESP_ERR_INVALID_STATE;
    stand_.cancel();
    esp_err_t result = joints_.emergencyStop();
    // Restore gains only after the torque-off transmission succeeds. Preserve
    // pending restoration for recovery if even the off request was uncertain.
    if (result == ESP_OK) result = restoreP();
    // A failed write does not prove physical torque is off. Require startup
    // checks again before arming from this fault state.
    state_ = result == ESP_OK ? HardwareState::kDisarmed : HardwareState::kFault;
    return result;
}

actuator::JointReadback LowerBodyRuntime::readPositions(const actuator::JointReadOptions& options) {
    return io_path_ == IoPath::kModern ? joints_.readState() : joints_.readPositions(options);
}

esp_err_t LowerBodyRuntime::writePositions(const actuator::JointArray& command,
    const actuator::JointMotionOptions& options, int* invalid_joint) {
    return writePositions(command, options, invalid_joint, nullptr);
}

esp_err_t LowerBodyRuntime::writePositions(const actuator::JointArray& command,
    const actuator::JointMotionOptions& options, int* invalid_joint, const pose::StandJointRange* stand) {
    if (invalid_joint != nullptr) *invalid_joint = -1;
    if (state_ != HardwareState::kArmed) return ESP_ERR_INVALID_STATE;
    return io_path_ == IoPath::kModern ? joints_.writeGoalPositions(command, invalid_joint, stand)
                                      : joints_.writePositions(command, options, invalid_joint, stand);
}

esp_err_t LowerBodyRuntime::readRegister(int joint, std::uint8_t address,
    std::uint8_t* data, std::size_t size, std::uint8_t* servo_status) {
    return joints_.readRegister(joint, address, data, size, servo_status);
}

esp_err_t LowerBodyRuntime::beginStand(const actuator::JointArray& from,
    const actuator::JointArray& target, std::uint32_t duration_ms) {
    if (state_ != HardwareState::kArmed) return ESP_ERR_INVALID_STATE;
    int bad_joint = -1;
    if (duration_ms == 0 || !pose::withinLimits(target, bad_joint)) return ESP_ERR_INVALID_ARG;
    for (float value : from) if (!std::isfinite(value)) return ESP_ERR_INVALID_ARG;
    stand_.begin(from, target, duration_ms);
    return ESP_OK;
}

StandSample LowerBodyRuntime::advanceStand(std::uint32_t dt_ms) {
    return stand_.advance(dt_ms);
}

diagnostics::ControlCycleSample LowerBodyRuntime::step(std::uint32_t dt_ms, bool estimator_monitor) {
    diagnostics::ControlCycleSample sample;
    sample.measured_rad.fill(std::numeric_limits<float>::quiet_NaN());
    sample.started_us = esp_timer_get_time();
    sample.held_rad = controller_.output();
    last_calibration_ = updateImu(dt_ms / 1000.0f);
    sample.imu_done_us = esp_timer_get_time();
    // Emergency tilt is checked before potentially blocking encoder reads.
    const auto& imu = imu_.sample();
    if (controller_.active() && imu.valid &&
        std::max(std::fabs(imu.roll_rad), std::fabs(imu.pitch_rad)) > controller_.config().emergency_tilt_rad) {
        sample.events.fault = ControlFault::kTilt;
        sample.stop_error = disarm();
    } else {
        if (controller_.active() ? controller_.readbackEnabled() : estimator_monitor) {
            const auto measured = readPositions();
            sample.read_attempted = true;
            sample.measured_rad = measured.position_rad;
            sample.velocity_rad_s = measured.velocity_rad_s;
            sample.velocity_raw = measured.velocity_raw;
            sample.servo_status = measured.servo_status;
            if (io_path_ == IoPath::kModern) {
                sample.sync_read_started_us = measured.started_us;
                sample.sync_read_finished_us = measured.finished_us;
            }
            sample.read_completed_us = measured.read_completed_us;
            for (int j = 0; j < NUM_JOINTS; ++j)
                if (measured.error[j] == ESP_OK) sample.valid_mask |= 1u << j;
            controller_.observe(measured.position_rad, sample.valid_mask, dt_ms);
        }
        sample.read_done_us = esp_timer_get_time();
        sample.events = controller_.step(imu, dt_ms, estimator_monitor);
        sample.compute_done_us = esp_timer_get_time();
        if (sample.events.fault != ControlFault::kNone) sample.stop_error = disarm();
    }
    if (sample.read_done_us == 0) sample.read_done_us = esp_timer_get_time();
    if (sample.compute_done_us == 0) sample.compute_done_us = esp_timer_get_time();
    sample.command_rad = controller_.output();
    sample.write_begin_us = esp_timer_get_time();
    if (controller_.active()) {
        sample.write_attempted = true;
        sample.write_error = writePositions(sample.command_rad, motion_, &sample.events.invalid_joint,
                                            controller_.standJointRange());
        if (sample.write_error != ESP_OK) {
            sample.stop_error = disarm(); state_ = HardwareState::kFault;
        }
    }
    if (sample.events.stand_reached) {
        const auto restored = restoreP();
        if (restored != ESP_OK) {
            sample.write_error = restored; sample.stop_error = disarm(); state_ = HardwareState::kFault;
        }
    }
    sample.finished_us = esp_timer_get_time();
    sample.state = controller_.state();
    sample.phase = static_cast<std::uint8_t>(controller_.gait().command().phase);
    sample.swing = static_cast<std::uint8_t>(controller_.gait().command().swing);
    sample.steps = controller_.gait().command().steps;
    return sample;
}

bool LowerBodyRuntime::stationary() const {
    const auto state = controller_.state();
    return state == ControllerState::kUnarmed || state == ControllerState::kArmedHold ||
           state == ControllerState::kStanding;
}
bool LowerBodyRuntime::setIoPath(IoPath path) {
    if (!stationary()) return false;
    io_path_ = path; return true;
}
bool LowerBodyRuntime::setSoftStart(const SoftStartOptions& options) {
    if (state_ != HardwareState::kDisarmed) return false;
    soft_start_ = options; return true;
}
esp_err_t LowerBodyRuntime::restoreP() {
    esp_err_t first = ESP_OK;
    for (int j = 0; j < NUM_JOINTS; ++j) {
        if (!jointPresent(j)) { restore_p_[j] = false; continue; }
        if (!restore_p_[j]) continue;
        const auto result = joints_.writeVolatile(j, 21, original_p_[j]);
        if (result == ESP_OK) restore_p_[j] = false;
        else if (first == ESP_OK) first = result;
    }
    return first;
}
actuator::AccelerationLimitResult LowerBodyRuntime::setAccelerationLimit(std::uint8_t value, std::uint8_t policy) {
    const auto state = controller_.state();
    if (state_ != HardwareState::kArmed || (state != ControllerState::kStanding && state != ControllerState::kArmedHold))
        return {};
    return joints_.setAccelerationLimit(value, policy);
}

imu::CalibrationResult LowerBodyRuntime::updateImu(float first_dt_s) {
    ImuRaw raw{};
    const auto started_us = esp_timer_get_time();
    const bool succeeded = imu_available_ && imu_read_raw(raw);
    const std::int64_t now = esp_timer_get_time();
    imu_read_.attempted = imu_available_;
    imu_read_.succeeded = succeeded;
    imu_read_.read_us = imu_available_ ? now - started_us : 0;
    imu_read_.finished_us = now;
    if (!succeeded) {
        imu_.invalidate();
        return {};
    }
    last_imu_raw_ = raw;
    imu_read_.last_success_us = now;
    const float dt = last_imu_us_ == 0 ? first_dt_s : float(now - last_imu_us_) / 1.0e6f;
    last_imu_us_ = now;
    return imu_.process(raw, dt);
}

}  // namespace tilt::runtime
