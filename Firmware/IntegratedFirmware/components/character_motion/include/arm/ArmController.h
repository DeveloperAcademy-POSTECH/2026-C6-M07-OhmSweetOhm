#pragma once

#include <stdint.h>
#include <stddef.h>

#include "hardware/ServoOutput.h"
#include "core/CharacterAction.h"
#include "arm/ArmMotion.h"
#include "arm/ArmPose.h"
#include "core/Emotion.h"

class ArmController {
public:
    void begin(
        ServoOutput& leftShoulder,
        ServoOutput& leftArm,
        ServoOutput& rightShoulder,
        ServoOutput& rightArm
    );
    void update(unsigned long now);

    // 귀와 동일한 시작 시각을 전달할 때 사용
    void play(
        Emotion emotion,
        unsigned long startedAt
    );

    void play(CharacterAction action, unsigned long startedAt);

    bool isPlaying() const { return playing; }
    void release();
    void restoreNeutral();
    // Interrupt keyframes and output a logical pose.
    bool driveExternal(const ArmPose& pose, unsigned long now);

private:
    ServoOutput* leftShoulderServo = nullptr;
    ServoOutput* leftArmServo = nullptr;
    ServoOutput* rightShoulderServo = nullptr;
    ServoOutput* rightArmServo = nullptr;

    const ArmMotion* currentMotion = nullptr;

    size_t currentFrameIndex = 0;

    // 네 관절의 현재 논리 각도.
    ArmPose currentPose {
        0, 0, 0, 0
    };

    // 현재 키프레임이 시작된 순간의 논리 각도
    ArmPose frameStartPose {
        0, 0, 0, 0
    };

    unsigned long motionStartedAt = 0;
    unsigned long frameStartedAt = 0;
    unsigned long lastLogAt = 0;

    bool playing = false;
    bool holding = false;
    bool trembleSettled = false;

    static constexpr unsigned long LOG_INTERVAL_MS = 50;

    bool ensureServosAttached();
    bool playMotion(const ArmMotion& motion, unsigned long startedAt);

    void startFrame(unsigned long now);
    void updateMotion(unsigned long now);
    void updateTremble(const ArmKeyFrame& frame, unsigned long elapsed, unsigned long now);
    void advanceFrame(unsigned long now);
    void finishMotion(unsigned long now);

    ArmPose interpolatePose(
        const ArmPose& start,
        const ArmPose& target,
        float progress
    ) const;

    uint8_t interpolatePosition(
        uint8_t start,
        uint8_t target,
        float progress
    ) const;

    bool writePose(
        const ArmPose& pose,
        unsigned long now,
        bool forceLog = false
    );

    void logFrameStart(
        const ArmKeyFrame& frame
    ) const;
};
