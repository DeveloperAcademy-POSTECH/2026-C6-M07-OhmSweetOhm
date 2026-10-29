#include "arm/ArmPose.h"

namespace ArmPoses {

const ArmPose Neutral {
    0, 0,
    0, 0
};

const ArmPose Raised {
    160, 0,
    160, 0
};

const ArmPose HalfRaised {
    130, 0,
    130, 0
};

const ArmPose Opened {
    90, 30,
    90, 30
};

const ArmPose Drooped {
    0, 3,
    0, 3
};

const ArmPose Tucked {
    45, 10,
    45, 10
};

const ArmPose LeftRaised {
    150, 0,
    0, 0
};

const ArmPose RightRaised {
    0, 0,
    150, 0
};

// 왼팔을 든 채 팔 관절을 움직여 흔드는 자세
const ArmPose leftWaveIn = {
    150, 12,
    0, 0
};

// 왼쪽 어깨를 전방 90도까지 돌리고 팔 관절은 아래 방향으로 둔다.
const ArmPose offerHand = {
    90, 0,
    0, 0
};

const ArmPose leftArmRaised = {
    0, 60,
    0, 0
};

const ArmPose rightArmRaised = {
    0, 0,
    0, 60
};

}
