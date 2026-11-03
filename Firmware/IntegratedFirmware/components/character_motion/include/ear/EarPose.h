#pragma once

#include <stdint.h>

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

// 논리 각도: Perked 0도, Neutral 58도, Drooped 110도
uint8_t getLogicalAngle(EarPose pose);
