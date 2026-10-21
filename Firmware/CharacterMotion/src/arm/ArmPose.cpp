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
    90, 90,
    90, 90
};

const ArmPose Drooped {
    10, 0,
    10, 0
};

const ArmPose Tucked {
    45, 30,
    45, 30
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
