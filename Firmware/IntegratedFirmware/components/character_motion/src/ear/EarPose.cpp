#include "ear/EarPose.h"
#include "config/AppConfig.h"

EarPosePair bothEars(EarPose pose) {
    return {pose, pose};
}

// 기존 모션의 서보 출력은 유지하고 0..115 논리 각도로 변환한다.
// Perked=0, Neutral=58, Drooped=115.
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
