#pragma once

#include <stdint.h>

enum class MotionEasing : uint8_t {
    Linear,
    EaseInOut
};

float applyMotionEasing(
    float progress,
    MotionEasing easing
);