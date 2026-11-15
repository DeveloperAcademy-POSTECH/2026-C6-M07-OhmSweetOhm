#pragma once

#include "imu/ImuProcessor.h"
#include "diagnostics/ControlMeasurement.h"
#include "leg_actuator/JointActuatorGroup.h"

namespace tilt::runtime {

enum class HardwareState { kUninitialized, kDisarmed, kArmed, kFault };
enum class ArmStage { kReady, kReadPositions, kHoldMeasured, kSoftStart, kEnableTorque };
enum class IoPath { kModern, kLegacy };
struct SoftStartOptions { bool enabled = false; std::uint8_t p = 2; };

// Observation of the existing updateImu read only; no extra I2C transactions.
struct ImuReadObservation {
    bool attempted = false;
    bool succeeded = false;
    std::int64_t read_us = 0;
    std::int64_t finished_us = 0;
    std::int64_t last_success_us = 0;
};

struct StartupResult {
    esp_err_t error = ESP_ERR_INVALID_STATE;
    esp_err_t bus_error = ESP_ERR_INVALID_STATE;
    actuator::JointProbeResult joints;
    esp_err_t torque_off_error = ESP_ERR_INVALID_STATE;
    bool imu_available = false;
};

struct ArmResult {
    esp_err_t error = ESP_ERR_INVALID_STATE;
    ArmStage stage = ArmStage::kReady;
    int failed_joint = -1;
    actuator::JointReadback measured;
    // Result of torque-off cleanup if hold or torque-on failed.
    esp_err_t cleanup_error = ESP_OK;
};

using StandSample = pose::TransitionSample;

// Hardware lifecycle and stand transition shared by lower-body applications.
// One owner for the UART; no USB console, gait preset or application task.
class LowerBodyRuntime {
public:
    explicit LowerBodyRuntime(const imu::Mounting& mounting = {},
        const sts3215::BusConfig& bus_config = actuator::lowerBodyBusConfig());
    StartupResult initialize(bool initialize_imu = true, i2c_master_bus_t* imu_bus = nullptr,
                             bool imu_on_servo_error = false);
    ArmResult arm(const actuator::JointMotionOptions& motion = {},
                  const actuator::JointReadOptions& read = {3, true});
    esp_err_t disarm();
    HardwareState hardwareState() const { return state_; }
    bool imuAvailable() const { return imu_available_; }
    LowerBodyController& controller() { return controller_; }
    const LowerBodyController& controller() const { return controller_; }
    // Caller chooses when to invoke one lower-body cycle and supplies elapsed
    // model time. This method does not schedule itself or manage other devices.
    diagnostics::ControlCycleSample step(std::uint32_t dt_ms, bool estimator_monitor = false);
    const imu::CalibrationResult& lastCalibration() const { return last_calibration_; }
    bool setIoPath(IoPath path);
    IoPath ioPath() const { return io_path_; }
    bool setSoftStart(const SoftStartOptions& options);
    std::uint32_t servoTimeoutUs() const { return joints_.loopTimeoutUs(); }
    actuator::AccelerationLimitResult setAccelerationLimit(std::uint8_t value, std::uint8_t policy = 0);
    void setMotionOptions(const actuator::JointMotionOptions& options) { motion_ = options; }
    bool beginStanding(bool allow_outside_start = false) {
        return state_ == HardwareState::kArmed && controller_.beginStand(allow_outside_start);
    }

    actuator::JointReadback readPositions(const actuator::JointReadOptions& options = {});
    esp_err_t writePositions(const actuator::JointArray& command,
        const actuator::JointMotionOptions& options = {}, int* invalid_joint = nullptr);
    esp_err_t readRegister(int joint, std::uint8_t address, std::uint8_t* data,
                          std::size_t size, std::uint8_t* servo_status = nullptr);

    esp_err_t beginStand(const actuator::JointArray& from, const actuator::JointArray& target,
                         std::uint32_t duration_ms = 2000);
    StandSample advanceStand(std::uint32_t dt_ms);
    imu::CalibrationResult updateImu(float first_dt_s);
    imu::ImuProcessor& imuProcessor() { return imu_; }
    const imu::ImuProcessor& imuProcessor() const { return imu_; }
    const ImuRaw& lastImuRaw() const { return last_imu_raw_; }
    const ImuReadObservation& imuReadObservation() const { return imu_read_; }

private:
    esp_err_t writePositions(const actuator::JointArray& command,
        const actuator::JointMotionOptions& options, int* invalid_joint, const pose::StandJointRange* stand);
    bool stationary() const;
    esp_err_t restoreP();
    IoPath io_path_ = IoPath::kModern;
    SoftStartOptions soft_start_;
    std::array<std::uint8_t, NUM_JOINTS> original_p_{};
    std::array<bool, NUM_JOINTS> restore_p_{};
    sts3215::Sts3215Bus bus_;
    actuator::JointActuatorGroup joints_;
    imu::ImuProcessor imu_;
    HardwareState state_ = HardwareState::kUninitialized;
    bool imu_available_ = false;
    std::int64_t last_imu_us_ = 0;
    ImuRaw last_imu_raw_{};
    ImuReadObservation imu_read_;
    pose::JointTransition stand_;
    LowerBodyController controller_;
    actuator::JointMotionOptions motion_;
    imu::CalibrationResult last_calibration_;

};

}  // namespace tilt::runtime
