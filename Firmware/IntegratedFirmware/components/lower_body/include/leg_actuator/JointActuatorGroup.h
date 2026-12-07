#pragma once

#include <array>
#include <cstdint>
#include <optional>

#include "leg_actuator/Sts3215Bus.h"
#include "pose/JointMap.h"

namespace tilt::actuator {

using JointArray = pose::JointArray;
using JointTicks = std::array<std::uint16_t, NUM_JOINTS>;

// Robot-specific UART defaults. The caller owns and initializes the bus once.
sts3215::BusConfig lowerBodyBusConfig();

struct JointMotionOptions {
    std::uint16_t speed = 0;
    std::uint16_t move_time = 0;
    // nullopt preserves register 41; 0 explicitly requests maximum acceleration.
    std::optional<std::uint8_t> acceleration = std::nullopt;
};

struct JointReadOptions {
    std::uint32_t inter_joint_delay_ms = 0;
    bool stop_on_error = false;
};

struct JointProbeResult {
    JointProbeResult();
    std::array<esp_err_t, NUM_JOINTS> error{};
    std::array<std::uint8_t, NUM_JOINTS> servo_status{};
    int firstFailedJoint() const;
    bool complete() const { return firstFailedJoint() < 0; }
};

struct JointReadback {
    JointReadback();

    JointArray position_rad{};
    JointTicks position_ticks{};
    JointTicks velocity_raw{};
    JointArray velocity_rad_s{};
    std::array<std::uint8_t, NUM_JOINTS> servo_status{};
    std::array<esp_err_t, NUM_JOINTS> error{};
    // Host receipt times, meaningful per joint only for sequential reads.
    // SYNC_READ exposes started_us/finished_us for the whole transaction.
    std::array<std::int64_t, NUM_JOINTS> read_completed_us{};
    std::int64_t started_us = 0;
    std::int64_t finished_us = 0;

    bool complete() const;
    int firstFailedJoint() const;
};

// Applies the shared robot joint map without owning a UART, task, gait or clock.
// The borrowed bus must outlive this group; all clients should share that bus.
struct ServoAccelerationSnapshot {
    std::uint8_t lock = 0, r41 = 0, r85 = 0, r86 = 0;
    esp_err_t error = ESP_ERR_INVALID_STATE;
};
struct AccelerationLimitResult {
    esp_err_t error = ESP_ERR_INVALID_STATE;
    int failed_joint = -1;
    std::array<ServoAccelerationSnapshot, NUM_JOINTS> before{}, after_limit{}, after_policy{};
};

class JointActuatorGroup {
public:
    explicit JointActuatorGroup(sts3215::Sts3215Bus& bus) : bus_(bus) {}

    JointProbeResult probe(std::uint32_t inter_joint_delay_ms = 5);
    esp_err_t readRegister(int joint, std::uint8_t address, std::uint8_t* data,
                          std::size_t size, std::uint8_t* servo_status = nullptr);
    JointReadback readPositions(const JointReadOptions& options = {});
    JointReadback readState();
    void cacheVelocityPhases();
    std::uint32_t loopTimeoutUs() const { return bus_.loopTimeoutUs(); }
    esp_err_t writeGoalPositions(const JointArray& command, int* invalid_joint = nullptr,
                                 const pose::StandJointRange* stand = nullptr);
    esp_err_t holdMeasuredPositionOnly(const JointReadback& measured);
    // Writes only whitelisted temporary settings; never writes lock register 55.
    esp_err_t writeVolatile(int joint, std::uint8_t address, std::uint8_t value);
    ServoAccelerationSnapshot accelerationSnapshot(int joint);
    AccelerationLimitResult setAccelerationLimit(std::uint8_t value, std::uint8_t policy = 0);
    // Validates every joint before transmitting one SYNC_WRITE. Success means
    // UART transmission completed, not servo acknowledgement or target arrival.
    esp_err_t writePositions(const JointArray& command,
                            const JointMotionOptions& options = {},
                            int* invalid_joint = nullptr,
                            const pose::StandJointRange* stand = nullptr);
    // Reuses exact measured ticks before torque-on, even outside logical limits.
    // Incomplete readbacks are rejected without sending a packet or enabling torque.
    esp_err_t holdMeasured(const JointReadback& measured,
                          const JointMotionOptions& options = {});
    esp_err_t setTorque(bool enabled);
    esp_err_t emergencyStop();

private:
    sts3215::Sts3215Bus& bus_;
    std::array<std::uint8_t, NUM_JOINTS> phase_{};
    std::array<bool, NUM_JOINTS> phase_valid_{};
};

}  // namespace tilt::actuator
