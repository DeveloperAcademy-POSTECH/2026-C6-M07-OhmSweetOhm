#pragma once

#include <stdint.h>

struct ArmPose {
    // 모션에서 사용하는 논리 각도. 실제 서보 출력 각도는 캘리브레이션에서 변환한다.
    // Shoulder: 0 = down (default), 90 = forward, 180 = up
    uint8_t leftShoulder;
    // Arm: 0 = 아래(서보 90도), 60 = 좌우 제한 끝(서보 30/150도)
    uint8_t leftArm;
    // 오른팔도 같은 0~60 논리 각도를 사용하고, 서보 회전은 거울 방향으로 변환한다.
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
extern const ArmPose leftWaveIn;
extern const ArmPose offerHand;
extern const ArmPose leftArmRaised;
extern const ArmPose rightArmRaised;

}
