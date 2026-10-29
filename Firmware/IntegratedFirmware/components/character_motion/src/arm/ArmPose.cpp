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

}
