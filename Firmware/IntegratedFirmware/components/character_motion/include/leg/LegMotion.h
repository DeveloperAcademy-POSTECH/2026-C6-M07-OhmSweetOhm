#pragma once

#include <cstddef>
#include <cstdint>

#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "core/MotionEasing.h"
#include "leg/LegPose.h"

struct LegKeyFrame {
    LegPose pose;

    std::uint16_t moveDurationMs;
    std::uint16_t holdDurationMs;

    MotionEasing easing;
};

struct LegMotion {
    const LegKeyFrame* frames;
    std::size_t frameCount;
};

const LegMotion& getLegMotion(Emotion emotion);
const LegMotion& getLegActionMotion(CharacterAction action);
