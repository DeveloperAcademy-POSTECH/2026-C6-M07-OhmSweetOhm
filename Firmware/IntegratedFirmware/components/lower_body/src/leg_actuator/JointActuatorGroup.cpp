#include "leg_actuator/JointActuatorGroup.h"

#include <limits>
#include <utility>
#include "leg_actuator/Sts3215Protocol.h"
#include "esp_rom_sys.h"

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
    config.loop_timeout_us = config::hardware::kServoLoopTimeoutUs;
    config.rx_buffer_size = config::hardware::kServoRxBufferSize;
    config.tx_buffer_size = config::hardware::kServoTxBufferSize;
    return config;
}

JointProbeResult::JointProbeResult() {
    error.fill(ESP_ERR_INVALID_STATE);
    for (int joint = 0; joint < NUM_JOINTS; ++joint)
        if (!jointPresent(joint)) error[joint] = ESP_OK;
}

int JointProbeResult::firstFailedJoint() const {
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (error[joint] != ESP_OK) return joint;
    }
    return -1;
}

JointProbeResult JointActuatorGroup::probe(std::uint32_t inter_joint_delay_ms) {
    JointProbeResult result;
    for (const int joint : ACTIVE_JOINT) {
        result.error[joint] = bus_.ping(SERVO_ID[joint], &result.servo_status[joint]);
        if (inter_joint_delay_ms > 0) vTaskDelay(pdMS_TO_TICKS(inter_joint_delay_ms));
    }
    return result;
}

esp_err_t JointActuatorGroup::readRegister(int joint, std::uint8_t address,
                                          std::uint8_t* data, std::size_t size,
                                          std::uint8_t* servo_status) {
    if (joint < 0 || joint >= NUM_JOINTS) return ESP_ERR_INVALID_ARG;
    if (!jointPresent(joint)) {
        if (servo_status) *servo_status = 0;
        return ESP_ERR_NOT_SUPPORTED;
    }
    std::uint8_t status = 0;
    const auto result = bus_.readRegister(SERVO_ID[joint], address, data, size, &status);
    if (servo_status) *servo_status = status;
    if (address == 18 && size == 1) {
        phase_valid_[joint] = result == ESP_OK && status == 0;
        if (phase_valid_[joint]) phase_[joint] = data[0];
    }
    return result;
}

JointReadback::JointReadback() {
    position_rad.fill(std::numeric_limits<float>::quiet_NaN());
    velocity_rad_s.fill(std::numeric_limits<float>::quiet_NaN());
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

namespace {
void fillAbsentReadback(JointReadback& result, std::int64_t completed_us) {
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (jointPresent(joint)) continue;
        result.error[joint] = ESP_OK;
        result.position_rad[joint] = ABSENT_JOINT_RAD;
        result.position_ticks[joint] = ZERO_TICK[joint];
        result.velocity_rad_s[joint] = 0.0f;
        result.read_completed_us[joint] = completed_us;
    }
}
}  // namespace

JointReadback JointActuatorGroup::readPositions(const JointReadOptions& options) {
    JointReadback result;
    result.started_us = esp_timer_get_time();
    for (const int joint : ACTIVE_JOINT) {
        std::uint16_t tick = 0;
        result.error[joint] = bus_.readPosition(SERVO_ID[joint], tick,
            &result.servo_status[joint], bus_.loopTimeoutUs());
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
    fillAbsentReadback(result, result.finished_us);
    return result;
}

namespace {
bool commandToTicks(const JointArray& command, const pose::StandJointRange* stand,
                    JointTicks& ticks, int* invalid_joint) {
    int bad_joint = -1;
    if (pose::withinLimits(command, bad_joint, stand)) {
        for (int joint = 0; joint < NUM_JOINTS; ++joint) {
            if (!pose::radToTick(joint, command[joint], ticks[joint])) {
                bad_joint = joint;
                break;
            }
        }
    }
    if (invalid_joint) *invalid_joint = bad_joint;
    return bad_joint < 0;
}
}  // namespace

esp_err_t JointActuatorGroup::writePositions(const JointArray& command,
                                            const JointMotionOptions& options,
                                            int* invalid_joint,
                                            const pose::StandJointRange* stand) {
    JointTicks ticks{};
    if (!commandToTicks(command, stand, ticks, invalid_joint)) return ESP_ERR_INVALID_ARG;
    const auto active = pose::activeTicks(ticks);
    return bus_.syncWritePositions(ACTIVE_SERVO_ID.data(), active.data(), active.size(),
                                  options.speed, options.move_time, options.acceleration);
}

esp_err_t JointActuatorGroup::holdMeasured(const JointReadback& measured,
                                          const JointMotionOptions& options) {
    const int failed = measured.firstFailedJoint();
    if (failed >= 0) return measured.error[failed];
    const auto active = pose::activeTicks(measured.position_ticks);
    return bus_.syncWritePositions(ACTIVE_SERVO_ID.data(), active.data(), active.size(), options.speed,
                                  options.move_time, options.acceleration);
}

void JointActuatorGroup::cacheVelocityPhases() {
    for (const int j : ACTIVE_JOINT) {
        std::uint8_t status = 0;
        phase_valid_[j] = readRegister(j, 18, &phase_[j], 1, &status) == ESP_OK && status == 0;
    }
}

JointReadback JointActuatorGroup::readState() {
    JointReadback result;
    std::array<std::uint8_t, NUM_ACTIVE_JOINTS * 4> data{};
    std::array<esp_err_t, NUM_ACTIVE_JOINTS> errors;
    errors.fill(ESP_ERR_INVALID_STATE);
    std::array<std::uint8_t, NUM_ACTIVE_JOINTS> statuses{};
    result.started_us = esp_timer_get_time();
    bus_.syncRead(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS, 56, 4, data.data(),
        errors.data(), statuses.data());
    result.finished_us = esp_timer_get_time();
    fillAbsentReadback(result, result.finished_us);
    for (int slot = 0; slot < NUM_ACTIVE_JOINTS; ++slot) {
        const int j = ACTIVE_JOINT[slot];
        result.error[j] = errors[slot];
        result.servo_status[j] = statuses[slot];
        if (result.error[j] != ESP_OK) continue;
        const auto* p = data.data() + 4 * slot;
        result.position_ticks[j] = p[0] | (std::uint16_t(p[1]) << 8);
        result.velocity_raw[j] = p[2] | (std::uint16_t(p[3]) << 8);
        if (result.position_ticks[j] > sts3215::kPositionMax) {
            result.error[j] = ESP_ERR_INVALID_RESPONSE; continue;
        }
        result.position_rad[j] = pose::tickToRad(j, result.position_ticks[j]);
        if (phase_valid_[j]) result.velocity_rad_s[j] = JOINT_SIGN[j] *
            sts3215::protocol::speedRadS(result.velocity_raw[j], phase_[j]);
    }
    return result;
}

esp_err_t JointActuatorGroup::writeGoalPositions(const JointArray& command, int* invalid_joint,
                                                const pose::StandJointRange* stand) {
    JointTicks ticks{};
    if (!commandToTicks(command, stand, ticks, invalid_joint)) return ESP_ERR_INVALID_ARG;
    const auto active = pose::activeTicks(ticks);
    return bus_.syncWriteGoalPositions(ACTIVE_SERVO_ID.data(), active.data(), active.size());
}
esp_err_t JointActuatorGroup::holdMeasuredPositionOnly(const JointReadback& measured) {
    const int failed = measured.firstFailedJoint();
    if (failed >= 0) return measured.error[failed];
    const auto active = pose::activeTicks(measured.position_ticks);
    return bus_.syncWriteGoalPositions(ACTIVE_SERVO_ID.data(), active.data(), active.size());
}

esp_err_t JointActuatorGroup::writeVolatile(int joint, std::uint8_t address, std::uint8_t value) {
    if (joint < 0 || joint >= NUM_JOINTS || (address != 21 && address != 41 && address != 85) ||
        ((address == 41 || address == 85) && value == 255)) return ESP_ERR_INVALID_ARG;
    if (!jointPresent(joint)) return ESP_OK;
    std::uint8_t locked = 0, status = 0;
    auto result = readRegister(joint, 55, &locked, 1, &status);
    if (result != ESP_OK) return result;
    if (locked != 1 || status != 0) return ESP_ERR_INVALID_STATE;
    result = bus_.writeRegister(SERVO_ID[joint], address, &value, 1,
                               &status, sts3215::WriteAck::kRequire);
    if (result != ESP_OK) return result;
    if (status != 0) return ESP_ERR_INVALID_RESPONSE;
    std::uint8_t applied = 0;
    result = readRegister(joint, address, &applied, 1, &status);
    if (result == ESP_ERR_TIMEOUT) {
        esp_rom_delay_us(200);
        result = readRegister(joint, address, &applied, 1, &status);
    }
    if (result != ESP_OK) return result;
    // reg41 may be clamped by reg85; snapshots report the actual applied value.
    return status == 0 && (address == 41 || applied == value) ? ESP_OK : ESP_ERR_INVALID_RESPONSE;
}
ServoAccelerationSnapshot JointActuatorGroup::accelerationSnapshot(int joint) {
    ServoAccelerationSnapshot s;
    if (joint < 0 || joint >= NUM_JOINTS) { s.error = ESP_ERR_INVALID_ARG; return s; }
    s.error = ESP_OK;
    if (!jointPresent(joint)) return s;
    for (const auto& field : {std::pair<std::uint8_t, std::uint8_t*>{55, &s.lock},
        {85, &s.r85}, {86, &s.r86}, {41, &s.r41}}) {
        std::uint8_t status = 0;
        const auto e = readRegister(joint, field.first, field.second, 1, &status);
        if (e != ESP_OK || status != 0) { s.error = e != ESP_OK ? e : ESP_ERR_INVALID_RESPONSE; break; }
    }
    return s;
}
AccelerationLimitResult JointActuatorGroup::setAccelerationLimit(std::uint8_t value, std::uint8_t policy) {
    AccelerationLimitResult result;
    for (int j = 0; j < NUM_JOINTS; ++j) {
        if (jointPresent(j)) continue;
        result.before[j].error = ESP_OK;
        result.after_limit[j].error = ESP_OK;
        result.after_policy[j].error = ESP_OK;
    }
    if (value == 255 || policy == 255) { result.error = ESP_ERR_INVALID_ARG; return result; }
    // Preflight ALL locks before the first write. A later per-write check also
    // protects against an unexpected lock change between the read and write.
    for (const int j : ACTIVE_JOINT) {
        result.before[j] = accelerationSnapshot(j);
        if (result.before[j].error != ESP_OK || result.before[j].lock != 1) {
            result.failed_joint = j;
            result.error = result.before[j].error == ESP_OK ? ESP_ERR_INVALID_STATE : result.before[j].error;
            return result;
        }
    }
    for (const int j : ACTIVE_JOINT) {
        result.error = writeVolatile(j, 85, value);
        result.after_limit[j] = accelerationSnapshot(j);
        if (result.error == ESP_OK) result.error = result.after_limit[j].error;
        if (result.error == ESP_OK && result.after_limit[j].lock != 1) result.error = ESP_ERR_INVALID_STATE;
        if (result.error != ESP_OK) { result.failed_joint = j; return result; }
    }
    for (const int j : ACTIVE_JOINT) {
        result.error = writeVolatile(j, 41, policy);
        result.after_policy[j] = accelerationSnapshot(j);
        if (result.error == ESP_OK) result.error = result.after_policy[j].error;
        if (result.error == ESP_OK && result.after_policy[j].lock != 1) result.error = ESP_ERR_INVALID_STATE;
        if (result.error != ESP_OK) { result.failed_joint = j; return result; }
    }
    result.error = ESP_OK;
    return result;
}

esp_err_t JointActuatorGroup::setTorque(bool enabled) {
    const auto result = bus_.syncWriteTorque(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS, enabled);
    // Retry the old per-ID path once, but preserve the failed primary write so
    // the caller enters fault when physical torque state cannot be proven.
    if (result != ESP_OK) bus_.setTorqueAll(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS, enabled);
    return result;
}

esp_err_t JointActuatorGroup::emergencyStop() {
    return bus_.emergencyStop(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS);
}

}  // namespace tilt::actuator
