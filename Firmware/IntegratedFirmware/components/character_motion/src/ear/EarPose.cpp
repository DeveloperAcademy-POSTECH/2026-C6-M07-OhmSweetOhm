#include "ear/EarPose.h"
#include "config/AppConfig.h"

EarPosePair bothEars(EarPose pose) {
    return {pose, pose};
}

// 귀 모션을 0..110 논리 각도로 변환한다.
// Perked=0, Neutral=58, Drooped=110.
uint8_t getLogicalAngle(EarPose pose) {
    switch(pose) {
        case EarPose::Backward:
            return 104;

        case EarPose::Drooped:
            return AppConfig::EAR_LOGICAL_MAX_ANGLE;

        case EarPose::Tilted:
            return 81;

        case EarPose::Relaxed:
            return 70;

        case EarPose::Neutral:
            return AppConfig::EAR_LOGICAL_NEUTRAL_ANGLE;

        case EarPose::Perked:
            return AppConfig::EAR_LOGICAL_MIN_ANGLE;

        default:
            return AppConfig::EAR_LOGICAL_NEUTRAL_ANGLE;
    }
}
