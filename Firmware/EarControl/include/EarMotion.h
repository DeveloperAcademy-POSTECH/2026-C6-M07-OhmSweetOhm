#pragma once

#include <Arduino.h>
#include "EarEmotion.h"

enum class EarEasing : uint8_t {
    Linear,
    EaseInOut
};

struct EarKeyFrame {
    uint8_t leftAngle;
    uint8_t rightAngle;

    uint16_t moveDurationMs;
    uint16_t holdDurationMs;

    EarEasing easing;
};

struct EarMotion {
    const EarKeyFrame* frames;
    size_t frameCount;
};

const EarMotion& getEarMotion(EarEmotion emotion);