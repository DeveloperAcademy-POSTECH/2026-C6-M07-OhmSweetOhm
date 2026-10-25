#pragma once

#include <stdint.h>
#include <cstddef>

#include "core/Emotion.h"
#include "ear/EarPose.h"

enum class EarEasing : uint8_t {
    Linear,
    EaseInOut
};

struct EarKeyFrame {
    EarPosePair pose;

    uint16_t moveDurationMs;
    uint16_t holdDurationMs;

    EarEasing easing;
};

struct EarMotion {
    const EarKeyFrame* frames;
    size_t frameCount;
};

const EarMotion& getEarMotion(
    Emotion emotion
);