#pragma once

#include <cstddef>
#include <stdint.h>

#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "core/MotionEasing.h"
#include "head_pitch/HeadPitchPose.h"

struct HeadPitchKeyFrame {
    HeadPitchPose pose;
    uint16_t moveDurationMs;
    uint16_t holdDurationMs;
    MotionEasing easing;
};

struct HeadPitchMotion {
    const HeadPitchKeyFrame* frames;
    size_t frameCount;
};

const HeadPitchMotion& getHeadPitchMotion(Emotion emotion);
const HeadPitchMotion& getHeadPitchActionMotion(CharacterAction action);
const HeadPitchMotion& getHeadPitchNoddingMotion();
