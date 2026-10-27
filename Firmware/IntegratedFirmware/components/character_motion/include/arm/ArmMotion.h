#pragma once

#include <stdint.h>
#include <cstddef>

#include "arm/ArmPose.h"
#include "core/Emotion.h"
#include "core/MotionEasing.h"

struct ArmKeyFrame {
    ArmPose pose;

    uint16_t moveDurationMs;
    uint16_t holdDurationMs;

    MotionEasing easing;
};

struct ArmMotion {
    const ArmKeyFrame* frames;
    size_t frameCount;
};

const ArmMotion& getArmMotion(
    Emotion emotion
);