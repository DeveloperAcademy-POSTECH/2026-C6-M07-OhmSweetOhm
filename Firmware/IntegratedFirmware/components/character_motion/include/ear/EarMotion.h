#pragma once

#include <stdint.h>
#include <cstddef>

#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "ear/EarPose.h"

enum class EarEasing : uint8_t {
    Linear,
    EaseInOut
};

struct EarTremble {
    uint8_t amplitude;   // 논리 위치 단위 (-100 ~ 100), 서보 각도 아님
    uint16_t intervalMs; // 떨림 방향을 바꾸는 간격
    uint16_t delayMs;    // 목표 자세에 도착한 뒤 떨림을 시작할 때까지의 시간
};

struct EarKeyFrame {
    EarPosePair pose;

    uint16_t moveDurationMs;
    uint16_t holdDurationMs;

    EarEasing easing;
    EarTremble tremble = {0, 0, 0};
};

struct EarMotion {
    const EarKeyFrame* frames;
    size_t frameCount;
};

const EarMotion& getEarMotion(
    Emotion emotion
);

const EarMotion& getEarActionMotion(CharacterAction action);
