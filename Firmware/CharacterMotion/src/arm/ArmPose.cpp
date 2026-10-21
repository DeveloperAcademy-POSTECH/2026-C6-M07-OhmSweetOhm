#include "arm/ArmPose.h"

namespace ArmPoses {

const ArmPose Neutral {
    0, 20,
    0, 20
};

const ArmPose Raised {
    155, 20,
    155, 20
};

const ArmPose HalfRaised {
    130, 20,
    130, 20
};

const ArmPose Opened {
    90, 90,
    90, 90
};

const ArmPose Drooped {
    10, 20,
    10, 20
};

const ArmPose Tucked {
    45, 30,
    45, 30
};

const ArmPose LeftRaised {
    150, 20,
    0, 20
};

const ArmPose RightRaised {
    0, 20,
    150, 20
};

}
