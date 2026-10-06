#pragma once

#include <Arduino.h>

enum class EarPose : uint8_t {
    Relaxed,
    Neutral,
    Perked,
    Backward,
    Drooped,
    Tilted
};

struct EarPosePair {
    EarPose left;
    EarPose right;
};

EarPosePair bothEars(EarPose pose);

int8_t getLogicalPosition(EarPose pose);
