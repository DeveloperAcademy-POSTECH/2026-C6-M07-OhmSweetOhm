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
    std::array<esp_err_t, NUM_JOINTS> error{};
    // Host receipt times, not simultaneous servo-side sampling times.
    std::array<std::int64_t, NUM_JOINTS> read_completed_us{};
    std::int64_t started_us = 0;
    std::int64_t finished_us = 0;

    bool complete() const;
    int firstFailedJoint() const;
};

// Applies the shared robot joint map without owning a UART, task, gait or clock.
// The borrowed bus must outlive this group; all clients should share that bus.
class JointActuatorGroup {
public:
    explicit JointActuatorGroup(sts3215::Sts3215Bus& bus) : bus_(bus) {}

    JointProbeResult probe(std::uint32_t inter_joint_delay_ms = 5);
    esp_err_t readRegister(int joint, std::uint8_t address, std::uint8_t* data,
                          std::size_t size, std::uint8_t* servo_status = nullptr);
    JointReadback readPositions(const JointReadOptions& options = {});
    // Validates every joint before transmitting one SYNC_WRITE. Success means
    // UART transmission completed, not servo acknowledgement or target arrival.
    esp_err_t writePositions(const JointArray& command,
                            const JointMotionOptions& options = {},
                            int* invalid_joint = nullptr);
    // Reuses exact measured ticks before torque-on, even outside logical limits.
    // Incomplete readbacks are rejected without sending a packet or enabling torque.
    esp_err_t holdMeasured(const JointReadback& measured,
                          const JointMotionOptions& options = {});
    esp_err_t setTorque(bool enabled);
    esp_err_t emergencyStop();

private:
    sts3215::Sts3215Bus& bus_;
};

}  // namespace tilt::actuator
