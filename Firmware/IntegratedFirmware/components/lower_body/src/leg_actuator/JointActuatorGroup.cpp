#include "leg_actuator/JointActuatorGroup.h"

#include <limits>

#include "config/HardwareConfig.h"
#include "esp_timer.h"
#include "freertos/task.h"

namespace tilt::actuator {

sts3215::BusConfig lowerBodyBusConfig() {
    sts3215::BusConfig config;
    config.uart_port = config::hardware::kServoUartPort;
    config.tx_pin = config::hardware::kServoUartTxPin;
    config.rx_pin = config::hardware::kServoUartRxPin;
    config.baud_rate = config::hardware::kServoUartBaudRate;
    config.response_timeout_ms = config::hardware::kServoResponseTimeoutMs;
    config.rx_buffer_size = config::hardware::kServoRxBufferSize;
    config.tx_buffer_size = config::hardware::kServoTxBufferSize;
    return config;
}

JointProbeResult::JointProbeResult() {
    error.fill(ESP_ERR_INVALID_STATE);
}

int JointProbeResult::firstFailedJoint() const {
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (error[joint] != ESP_OK) return joint;
    }
    return -1;
}

JointProbeResult JointActuatorGroup::probe(std::uint32_t inter_joint_delay_ms) {
    JointProbeResult result;
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        result.error[joint] = bus_.ping(SERVO_ID[joint], &result.servo_status[joint]);
        if (inter_joint_delay_ms > 0) vTaskDelay(pdMS_TO_TICKS(inter_joint_delay_ms));
    }
    return result;
}

esp_err_t JointActuatorGroup::readRegister(int joint, std::uint8_t address,
                                          std::uint8_t* data, std::size_t size,
                                          std::uint8_t* servo_status) {
    if (joint < 0 || joint >= NUM_JOINTS) return ESP_ERR_INVALID_ARG;
    return bus_.readRegister(SERVO_ID[joint], address, data, size, servo_status);
}

JointReadback::JointReadback() {
    position_rad.fill(std::numeric_limits<float>::quiet_NaN());
    error.fill(ESP_ERR_INVALID_STATE);  // Also marks joints not attempted yet.
}

int JointReadback::firstFailedJoint() const {
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (error[joint] != ESP_OK) return joint;
    }
    return -1;
}

bool JointReadback::complete() const {
    return firstFailedJoint() < 0;
}

JointReadback JointActuatorGroup::readPositions(const JointReadOptions& options) {
    JointReadback result;
    result.started_us = esp_timer_get_time();
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        std::uint16_t tick = 0;
        result.error[joint] = bus_.readPosition(SERVO_ID[joint], tick);
        result.read_completed_us[joint] = esp_timer_get_time();
        if (result.error[joint] == ESP_OK) {
            result.position_ticks[joint] = tick;
            result.position_rad[joint] = pose::tickToRad(joint, tick);
        } else if (options.stop_on_error) {
            break;
        }
        if (options.inter_joint_delay_ms > 0) {
            vTaskDelay(pdMS_TO_TICKS(options.inter_joint_delay_ms));
        }
    }
    result.finished_us = esp_timer_get_time();
    return result;
}

esp_err_t JointActuatorGroup::writePositions(const JointArray& command,
                                            const JointMotionOptions& options,
                                            int* invalid_joint) {
    int bad_joint = -1;
    JointTicks ticks{};
    if (!pose::withinLimits(command, bad_joint)) {
        if (invalid_joint != nullptr) *invalid_joint = bad_joint;
        return ESP_ERR_INVALID_ARG;
    }
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (!pose::radToTick(joint, command[joint], ticks[joint])) {
            if (invalid_joint != nullptr) *invalid_joint = joint;
            return ESP_ERR_INVALID_ARG;
        }
    }
    if (invalid_joint != nullptr) *invalid_joint = -1;
    return bus_.syncWritePositions(SERVO_ID, ticks.data(), ticks.size(),
                                  options.speed, options.move_time, options.acceleration);
}

esp_err_t JointActuatorGroup::holdMeasured(const JointReadback& measured,
                                          const JointMotionOptions& options) {
    const int failed = measured.firstFailedJoint();
    if (failed >= 0) return measured.error[failed];
    return bus_.syncWritePositions(SERVO_ID, measured.position_ticks.data(),
                                  measured.position_ticks.size(), options.speed,
                                  options.move_time, options.acceleration);
}

esp_err_t JointActuatorGroup::setTorque(bool enabled) {
    return bus_.setTorqueAll(SERVO_ID, NUM_JOINTS, enabled);
}

esp_err_t JointActuatorGroup::emergencyStop() {
    return bus_.emergencyStop(SERVO_ID, NUM_JOINTS);
}

}  // namespace tilt::actuator
