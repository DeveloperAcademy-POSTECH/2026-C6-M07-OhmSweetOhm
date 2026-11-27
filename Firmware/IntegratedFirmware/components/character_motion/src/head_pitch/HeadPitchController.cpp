#include "head_pitch/HeadPitchController.h"

#include <algorithm>

#include "config/AppConfig.h"
#include "core/MotionEasing.h"
#include "esp_log.h"

namespace {

constexpr char TAG[] = "HeadPitchController";

}  // namespace

void HeadPitchController::begin() {
    servo.setPeriodHertz(50);
    servo.attach(
        AppConfig::HEAD_PITCH_PIN,
        AppConfig::HEAD_PITCH_SERVO_MIN_US,
        AppConfig::HEAD_PITCH_SERVO_MAX_US
    );

    currentMotion = nullptr;
    currentFrameIndex = 0;
    currentOffset = 0;
    frameStartOffset = 0;
    motionStartedAt = 0;
    frameStartedAt = 0;
    playing = false;
    holding = false;

    writePose(HeadPitchPoses::Neutral);
    ESP_LOGI(
        TAG,
        "Head pitch started on GPIO%u",
        static_cast<unsigned int>(AppConfig::HEAD_PITCH_PIN)
    );
}

void HeadPitchController::update(unsigned long now) {
    if (playing) {
        updateMotion(now);
    }
}

void HeadPitchController::play(Emotion emotion, unsigned long startedAt) {
    playMotion(getHeadPitchMotion(emotion), startedAt);
    ESP_LOGI(TAG, "Playing emotion: %u", static_cast<unsigned int>(emotion));
}

void HeadPitchController::play(CharacterAction action, unsigned long startedAt) {
    if (!isValidCharacterAction(static_cast<uint8_t>(action))) {
        return;
    }

    playMotion(getHeadPitchActionMotion(action), startedAt);
    ESP_LOGI(TAG, "Playing head pitch action: %u", static_cast<unsigned int>(action));
}

void HeadPitchController::playNodding(unsigned long startedAt) {
    playMotion(getHeadPitchNoddingMotion(), startedAt);
    ESP_LOGI(TAG, "Playing listening nod");
}

void HeadPitchController::playMotion(const HeadPitchMotion& motion, unsigned long startedAt) {
    currentMotion = &motion;
    currentFrameIndex = 0;
    motionStartedAt = startedAt;
    playing = true;
    holding = false;

    if (currentMotion->frameCount == 0) {
        finishMotion(startedAt);
        return;
    }

    startFrame(startedAt);
}

void HeadPitchController::startFrame(unsigned long now) {
    if (currentMotion == nullptr || currentFrameIndex >= currentMotion->frameCount) {
        finishMotion(now);
        return;
    }

    frameStartOffset = currentOffset;
    frameStartedAt = now;
    holding = false;
}

void HeadPitchController::updateMotion(unsigned long now) {
    if (currentMotion == nullptr || currentFrameIndex >= currentMotion->frameCount) {
        finishMotion(now);
        return;
    }

    const HeadPitchKeyFrame& frame = currentMotion->frames[currentFrameIndex];
    const unsigned long elapsed = now - frameStartedAt;

    if (!holding) {
        float progress = frame.moveDurationMs == 0
            ? 1.0f
            : static_cast<float>(elapsed) / static_cast<float>(frame.moveDurationMs);
        progress = std::min(progress, 1.0f);

        const float easedProgress = applyMotionEasing(progress, frame.easing);
        const float interpolatedOffset = static_cast<float>(frameStartOffset) +
            (static_cast<float>(frame.pose.offsetDegrees) - frameStartOffset) * easedProgress;

        writeOffset(static_cast<int>(interpolatedOffset +
            (interpolatedOffset >= 0.0f ? 0.5f : -0.5f)));

        if (progress >= 1.0f) {
            writePose(frame.pose);
            holding = true;
            frameStartedAt = now;

            if (frame.holdDurationMs == 0) {
                advanceFrame(now);
            }
        }
        return;
    }

    if (elapsed >= frame.holdDurationMs) {
        advanceFrame(now);
    }
}

void HeadPitchController::advanceFrame(unsigned long now) {
    ++currentFrameIndex;
    if (currentMotion == nullptr || currentFrameIndex >= currentMotion->frameCount) {
        finishMotion(now);
        return;
    }

    startFrame(now);
}

void HeadPitchController::finishMotion(unsigned long now) {
    const unsigned long elapsed = now - motionStartedAt;
    playing = false;
    holding = false;
    currentMotion = nullptr;
    currentFrameIndex = 0;

    ESP_LOGI(TAG, "Motion completed at %lu ms, elapsed=%lu ms", now, elapsed);
}

void HeadPitchController::writePose(const HeadPitchPose& pose) {
    writeOffset(pose.offsetDegrees);
}

void HeadPitchController::writeOffset(int offsetDegrees) {
    const int safeOffset = std::clamp(
        offsetDegrees,
        static_cast<int>(AppConfig::HEAD_PITCH_MIN_OFFSET),
        static_cast<int>(AppConfig::HEAD_PITCH_MAX_OFFSET)
    );

    currentOffset = static_cast<int8_t>(safeOffset);
    servo.write(AppConfig::HEAD_PITCH_CENTER_ANGLE + safeOffset);
}

void HeadPitchController::release() {
    playing = holding = false; currentMotion = nullptr; currentFrameIndex = 0; servo.release();
}
void HeadPitchController::restoreNeutral() {
    playing = holding = false; currentMotion = nullptr; currentFrameIndex = 0;
    writePose(HeadPitchPoses::Neutral); frameStartOffset = currentOffset;
}

void HeadPitchController::driveExternal(int8_t offsetDegrees) {
    playing = holding = false; currentMotion = nullptr; currentFrameIndex = 0;
    writeOffset(offsetDegrees); frameStartOffset = currentOffset;
}
