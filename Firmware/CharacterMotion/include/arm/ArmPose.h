#pragma once

#include <Arduino.h>

struct ArmPose {
    // 모션에서 사용하는 논리 관절 각도. 손끝의 절대 방향은 어깨 자세에 따라 달라진다.
    // Shoulder: 0 = down (default), 90 = forward, 180 = up
    uint8_t leftShoulder;
    // Arm: 어깨 0도에서 0 = down (default), 90 = outward, 180 = up
    uint8_t leftArm;
    // 오른팔도 같은 논리 각도를 사용하고, 서보 회전은 거울 방향으로 변환한다.
    uint8_t rightShoulder;
    uint8_t rightArm;
};

namespace ArmPoses {

extern const ArmPose Neutral;
extern const ArmPose Raised;
extern const ArmPose HalfRaised;
extern const ArmPose Opened;
extern const ArmPose Drooped;
extern const ArmPose Tucked;
extern const ArmPose LeftRaised;
extern const ArmPose RightRaised;

}
