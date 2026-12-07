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

bool motionWithinSpeedLimit(const LegMotion& motion, const LegPose& start,
                            unsigned long& firstMoveMs) {
    LegPose previous = start;
    for (std::size_t frameIndex = 0; frameIndex < motion.frameCount; ++frameIndex) {
        const LegKeyFrame& frame = motion.frames[frameIndex];
        if (frame.moveDurationMs == 0) {
            ESP_LOGW(TAG, "Leg motion rejected: frame=%u has zero move duration", unsigned(frameIndex));
            return false;
        }
        int badJoint = -1;
        if (!tilt::pose::withinLimits(frame.pose, badJoint)) {
            ESP_LOGW(TAG, "Leg motion rejected: position limit frame=%u joint=%s id=%u target=%.2f deg range=[%.2f,%.2f] deg",
                unsigned(frameIndex), tilt::JOINT_NAME[badJoint], unsigned(tilt::SERVO_ID[badJoint]),
                double(frame.pose[badJoint] / tilt::DEG2RAD),
                double(tilt::jointLimit(badJoint).minimum_rad / tilt::DEG2RAD),
                double(tilt::jointLimit(badJoint).maximum_rad / tilt::DEG2RAD));
            return false;
        }

        const float maximumSlope = frame.easing == MotionEasing::EaseInOut ? 1.5f : 1.0f;
        unsigned long moveMs = frame.moveDurationMs;
        for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
            const float distance = std::fabs(frame.pose[joint] - previous[joint]);
            const float limit = tilt::config::safety::kMaximumJointVelocityRadiansPerSecond[joint];
            const float speed = distance * maximumSlope * 1000.0f / frame.moveDurationMs;
            if (speed > limit) {
                if (frameIndex == 0) {
                    // Encoder stand tolerance can add travel to the first segment.
                    // Extend that segment, never the allowed velocity or joint range.
                    const auto required = static_cast<unsigned long>(std::ceil(distance * maximumSlope * 1000.0f / limit)) + 1;
                    if (required > moveMs) moveMs = required;
                    ESP_LOGI(TAG, "Leg first frame extended: joint=%s from=%.2f to=%.2f deg speed=%.2f limit=%.2f deg/s move=%lu ms",
                        tilt::JOINT_NAME[joint], double(previous[joint] / tilt::DEG2RAD),
                        double(frame.pose[joint] / tilt::DEG2RAD), double(speed / tilt::DEG2RAD),
                        double(limit / tilt::DEG2RAD), moveMs);
                } else {
                    ESP_LOGW(TAG, "Leg motion rejected: speed limit frame=%u joint=%s from=%.2f to=%.2f deg speed=%.2f limit=%.2f deg/s",
                        unsigned(frameIndex), tilt::JOINT_NAME[joint], double(previous[joint] / tilt::DEG2RAD),
                        double(frame.pose[joint] / tilt::DEG2RAD), double(speed / tilt::DEG2RAD), double(limit / tilt::DEG2RAD));
                    return false;
                }
            }
        }
        if (frameIndex == 0) firstMoveMs = moveMs;
        previous = frame.pose;
    }
    return true;
}

}  //  namespace

bool LegController::readCurrentPose(LegPose& pose) {
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        if (!tilt::jointPresent(joint)) {
            pose[joint] = tilt::ABSENT_JOINT_RAD;
            continue;
        }
        std::uint16_t ticks = 0;
        std::uint8_t status = 0;
        const esp_err_t result = bus.readPosition(tilt::SERVO_ID[joint], ticks, &status);
        if (result != ESP_OK || status != 0) {
            ESP_LOGE(TAG, "Position read failed: joint=%s id=%u error=%s status=0x%02x",
                tilt::JOINT_NAME[joint], unsigned(tilt::SERVO_ID[joint]), esp_err_to_name(result), unsigned(status));
            return false;
        }
        pose[joint] = tilt::pose::tickToRad(joint, ticks);
    }
    int badJoint = -1;
    if (!tilt::pose::withinLimits(pose, badJoint)) {
        ESP_LOGW(TAG, "Leg initialization rejected: position limit joint=%s id=%u measured=%.2f deg range=[%.2f,%.2f] deg",
            tilt::JOINT_NAME[badJoint], unsigned(tilt::SERVO_ID[badJoint]), double(pose[badJoint] / tilt::DEG2RAD),
            double(tilt::jointLimit(badJoint).minimum_rad / tilt::DEG2RAD),
            double(tilt::jointLimit(badJoint).maximum_rad / tilt::DEG2RAD));
        return false;
    }
    return true;
}

bool LegController::begin() {
    if (playing) {
        ESP_LOGW(TAG, "Leg synchronization rejected: motion still playing");
        return false;
    }
    stop();
    ready = false;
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
            ESP_LOGW(TAG, "Leg initialization rejected: stand mismatch joint=%s id=%u measured=%.2f neutral=%.2f error=%.2f tolerance=%.2f deg",
                tilt::JOINT_NAME[joint], unsigned(tilt::SERVO_ID[joint]),
                double(measured[joint] / tilt::DEG2RAD), double(neutral[joint] / tilt::DEG2RAD),
                double((measured[joint] - neutral[joint]) / tilt::DEG2RAD), double(kBootPoseToleranceRad / tilt::DEG2RAD));
            bus.deinitialize();
            return false;
        }
    }

    currentPose = measured;
    frameStartPose = measured;
    ready = true;
    playing = false;
    ESP_LOGI(TAG, "Leg emotion ready: synchronized measured stand pose");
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

    const auto active = tilt::pose::activeTicks(ticks);
    const esp_err_t result = bus.syncWritePositions(
        tilt::ACTIVE_SERVO_ID.data(), active.data(), active.size());
    if (result != ESP_OK) {
        ESP_LOGE(TAG, "Leg position write failed: %s", esp_err_to_name(result));
        return false;
    }
    currentPose = pose;
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint)
        if (!tilt::jointPresent(joint)) currentPose[joint] = tilt::ABSENT_JOINT_RAD;
    return true;
}

bool LegController::playMotion(const LegMotion& motion, unsigned long startedAt) {
    if (!ready) {
        ESP_LOGW(TAG, "Leg motion skipped: not ready (initialization failed; resynchronize after stand/handoff)");
        return false;
    }
    if (motion.frameCount == 0 || motion.frames == nullptr) {
        ESP_LOGW(TAG, "Leg motion rejected: empty keyframes");
        return false;
    }
    unsigned long firstMoveMs = 0;
    if (!motionWithinSpeedLimit(motion, currentPose, firstMoveMs)) return false;
    firstFrameMoveDurationMs = firstMoveMs;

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
    if (!playing && action != CharacterAction::Dance) return false;
    return playMotion(getLegActionMotion(action), startedAt);
}

void LegController::update(unsigned long now) {
    if (!ready || !playing || now - lastUpdateAt < tilt::CONTROL_PERIOD_MS) return;
    lastUpdateAt = now;

    while (currentMotion != nullptr && currentFrameIndex < currentMotion->frameCount) {
        const LegKeyFrame& frame = currentMotion->frames[currentFrameIndex];
        const unsigned long elapsed = now - frameStartedAt;
        const unsigned long moveMs = currentFrameIndex == 0 ? firstFrameMoveDurationMs : frame.moveDurationMs;
        const unsigned long total = moveMs + frame.holdDurationMs;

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

        if (elapsed >= moveMs && currentPose == frame.pose) return;

        const float progress = elapsed >= moveMs ? 1.0f :
            static_cast<float>(elapsed) / moveMs;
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
        bus.emergencyStop(tilt::ACTIVE_SERVO_ID.data(), tilt::NUM_ACTIVE_JOINTS);
    }
    ready = false;
}
