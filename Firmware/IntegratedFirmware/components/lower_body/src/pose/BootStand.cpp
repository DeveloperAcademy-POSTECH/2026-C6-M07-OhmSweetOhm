#include "pose/BootStand.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

#include "config/tilt_config.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "leg_actuator/Sts3215Bus.h"
#include "pose/JointMap.h"

namespace tilt::pose {

// Legacy standalone helper. IntegratedFirmware uses LowerBodyService instead.
esp_err_t standOnBoot() {
    sts3215::Sts3215Bus bus;
    esp_err_t result = bus.initialize();
    if (result != ESP_OK) {
        return result;
    }

    std::array<std::uint16_t, NUM_JOINTS> start{};
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (!jointPresent(joint)) { start[joint] = ZERO_TICK[joint]; continue; }
        result = bus.readPosition(SERVO_ID[joint], start[joint]);
        if (result != ESP_OK) {
            return result;
        }
    }

    std::array<float, NUM_JOINTS> target_ticks{};
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        // Match tilt_rock's reversed stand. Roll is unchanged.
        const float angle = jointIndexInLeg(joint) == 0
            ? ZERO_POSE_RAD[joint] : -ZERO_POSE_RAD[joint];
        const auto& limit = jointLimit(joint);
        const float ticks = ZERO_TICK[joint] + JOINT_SIGN[joint] * angle / RAD_PER_TICK;
        if (angle < limit.minimum_rad || angle > limit.maximum_rad ||
            ticks < SERVO_POS_MIN || ticks > SERVO_POS_MAX) {
            return ESP_ERR_INVALID_STATE;
        }
        target_ticks[joint] = ticks;
    }

    // Write all measured positions as hold targets before enabling any torque.
    const auto active_start = activeTicks(start);
    result = bus.syncWritePositions(ACTIVE_SERVO_ID.data(), active_start.data(), active_start.size());
    if (result != ESP_OK) {
        return result;
    }
    result = bus.setTorqueAll(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS, true);
    if (result != ESP_OK) {
        bus.emergencyStop(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS);
        return result;
    }

    constexpr std::uint32_t duration_ms = 2000;
    constexpr TickType_t delay_ticks =
        std::max<TickType_t>(1, pdMS_TO_TICKS(CONTROL_PERIOD_MS));
    std::array<std::uint16_t, NUM_JOINTS> command{};
    for (std::uint32_t elapsed = 0; elapsed < duration_ms;) {
        vTaskDelay(delay_ticks);
        elapsed = std::min(duration_ms, elapsed + CONTROL_PERIOD_MS);
        const float t = static_cast<float>(elapsed) / duration_ms;
        const float blend = t * t * (3.0f - 2.0f * t);
        // Angle-to-tick conversion is affine, so tick interpolation gives the
        // same smooth transition while preserving the measured starting ticks.
        for (int joint = 0; joint < NUM_JOINTS; ++joint) {
            command[joint] = static_cast<std::uint16_t>(
                std::lround(start[joint] + (target_ticks[joint] - start[joint]) * blend));
        }
        const auto active_command = activeTicks(command);
        result = bus.syncWritePositions(ACTIVE_SERVO_ID.data(), active_command.data(), active_command.size());
        if (result != ESP_OK) {
            bus.emergencyStop(ACTIVE_SERVO_ID.data(), NUM_ACTIVE_JOINTS);
            return result;
        }
    }
    return ESP_OK;
}

}  // namespace tilt::pose
