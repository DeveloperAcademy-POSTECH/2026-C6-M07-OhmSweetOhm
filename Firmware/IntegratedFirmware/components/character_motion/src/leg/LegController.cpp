#include "leg/LegController.h"

#include <array>
#include <cmath>

#include "config/SafetyConfig.h"
#include "config/tilt_config.h"
#include "core/MotionEasing.h"
#include "esp_log.h"
#include "pose/JointMap.h"

namespace {

constexpr char TAG[] = "LegController";
constexpr float kBootPoseToleranceRad = 3.0f * tilt::DEG2RAD;

bool motionWithinSpeedLimit(const LegMotion& motion, const LegPose& start) {
    LegPose previous = start;
    for (std::size_t frameIndex = 0; frameIndex < motion.frameCount; ++frameIndex) {
        const LegKeyFrame& frame = motion.frames[frameIndex];
        if (frame.moveDurationMs == 0) return false;
        int badJoint = -1;
        if (!tilt::pose::withinLimits(frame.pose, badJoint)) return false;

        const float maximumSlope = frame.easing == MotionEasing::EaseInOut ? 1.5f : 1.0f;
        for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
            const float speed = std::fabs(frame.pose[joint] - previous[joint]) *
                maximumSlope * 1000.0f / frame.moveDurationMs;
            if (speed > tilt::config::safety::kMaximumJointVelocityRadiansPerSecond[joint]) {
                return false;
            }
        }
        previous = frame.pose;
    }
    return true;
}

}  //  namespace

bool LegController::readCurrentPose(LegPose& pose) {
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        std::uint16_t ticks = 0;
        const esp_err_t result = bus.readPosition(tilt::SERVO_ID[joint], ticks);
        if (result != ESP_OK) {
            ESP_LOGE(TAG, "Position read failed for joint %d: %s", joint, esp_err_to_name(result));
            return false;
        }
        pose[joint] = tilt::pose::tickToRad(joint, ticks);
    }
    int badJoint = -1;
    return tilt::pose::withinLimits(pose, badJoint);
}

bool LegController::begin() {
    if (ready) return true;
    const esp_err_t result = bus.initialize();
    if (result != ESP_OK) {
        ESP_LOGE(TAG, "Servo bus initialization failed: %s", esp_err_to_name(result));
        return false;
    }

    LegPose measured{};
    if (!readCurrentPose(measured)) {
        bus.deinitialize();
        return false;
    }

    const LegPose& neutral = LegPoses::Neutral;
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        if (std::fabs(measured[joint] - neutral[joint]) > kBootPoseToleranceRad) {
            ESP_LOGW(TAG, "Joint %d is not at the boot stand pose; leg motion disabled", joint);
            bus.deinitialize();
            return false;
        }
    }

    currentPose = measured;
    frameStartPose = measured;
    ready = true;
    playing = false;
    return true;
}

bool LegController::writePose(const LegPose& pose) {
    int badJoint = -1;
    if (!tilt::pose::withinLimits(pose, badJoint)) {
        ESP_LOGE(TAG, "Leg pose exceeds limit at joint %d", badJoint);
        return false;
    }

    std::array<std::uint16_t, tilt::NUM_JOINTS> ticks{};
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        if (!tilt::pose::radToTick(joint, pose[joint], ticks[joint])) {
            ESP_LOGE(TAG, "Leg pose cannot be converted at joint %d", joint);
            return false;
        }
    }

    const esp_err_t result = bus.syncWritePositions(
        tilt::SERVO_ID, ticks.data(), ticks.size());
    if (result != ESP_OK) {
        ESP_LOGE(TAG, "Leg position write failed: %s", esp_err_to_name(result));
        return false;
    }
    currentPose = pose;
    return true;
}

bool LegController::playMotion(const LegMotion& motion, unsigned long startedAt) {
    if (!ready || motion.frameCount == 0 || motion.frames == nullptr ||
        !motionWithinSpeedLimit(motion, currentPose)) {
        ESP_LOGW(TAG, "Leg motion skipped: not ready or motion exceeds joint limits");
        return false;
    }

    currentMotion = &motion;
    currentFrameIndex = 0;
    frameStartPose = currentPose;
    frameStartedAt = startedAt;
    lastUpdateAt = startedAt - tilt::CONTROL_PERIOD_MS;
    playing = true;
    return true;
}

bool LegController::play(Emotion emotion, unsigned long startedAt) {
    if (!isValidEmotion(static_cast<std::uint8_t>(emotion))) return false;
    if (emotion != Emotion::Disappointed && emotion != Emotion::Surprised && !playing) {
        return false;
    }
    return playMotion(getLegMotion(emotion), startedAt);
}

bool LegController::play(CharacterAction action, unsigned long startedAt) {
    if (!isValidCharacterAction(static_cast<std::uint8_t>(action))) return false;
    if (!playing) return false;
    return playMotion(getLegActionMotion(action), startedAt);
}

void LegController::update(unsigned long now) {
    if (!ready || !playing || now - lastUpdateAt < tilt::CONTROL_PERIOD_MS) return;
    lastUpdateAt = now;

    while (currentMotion != nullptr && currentFrameIndex < currentMotion->frameCount) {
        const LegKeyFrame& frame = currentMotion->frames[currentFrameIndex];
        const unsigned long elapsed = now - frameStartedAt;
        const unsigned long total = static_cast<unsigned long>(frame.moveDurationMs) +
            frame.holdDurationMs;

        if (elapsed >= total) {
            if (!writePose(frame.pose)) {
                emergencyStop();
                return;
            }
            ++currentFrameIndex;
            if (currentFrameIndex == currentMotion->frameCount) {
                stop();
                return;
            }
            frameStartPose = frame.pose;
            frameStartedAt += total;
            continue;
        }

        if (elapsed >= frame.moveDurationMs && currentPose == frame.pose) return;

        const float progress = elapsed >= frame.moveDurationMs ? 1.0f :
            static_cast<float>(elapsed) / frame.moveDurationMs;
        const float eased = applyMotionEasing(progress, frame.easing);
        LegPose output{};
        for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
            output[joint] = frameStartPose[joint] +
                (frame.pose[joint] - frameStartPose[joint]) * eased;
        }
        if (!writePose(output)) emergencyStop();
        return;
    }
    stop();
}

void LegController::stop() {
    playing = false;
    currentMotion = nullptr;
    currentFrameIndex = 0;
}

void LegController::emergencyStop() {
    stop();
    if (bus.isInitialized()) {
        bus.emergencyStop(tilt::SERVO_ID, tilt::NUM_JOINTS);
    }
    ready = false;
}
