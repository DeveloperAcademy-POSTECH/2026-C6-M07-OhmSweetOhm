#pragma once

#include <stdint.h>
#include <cstddef>

#include "arm/ArmPose.h"
#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "core/MotionEasing.h"

struct ArmTremble {
    int8_t shoulderOffset; // 기준 자세에서 움직일 논리 각도
    int8_t armOffset;
    uint16_t intervalMs;   // 기준 자세와 이동한 자세 사이의 이동 시간
    uint16_t delayMs;      // 목표 자세에 도착한 뒤 떨림 시작까지의 시간
    uint16_t durationMs;   // 떨림을 반복하는 시간
};

struct ArmKeyFrame {
    ArmPose pose;

    uint16_t moveDurationMs;
    uint16_t holdDurationMs;

    MotionEasing easing;
    ArmTremble tremble = {0, 0, 0, 0, 0};
};

struct ArmMotion {
    const ArmKeyFrame* frames;
    size_t frameCount;
};

const ArmMotion& getArmMotion(
    Emotion emotion
);

const ArmMotion& getArmActionMotion(CharacterAction action);
