#include "ear/EarPose.h"

EarPosePair bothEars(EarPose pose) {
    return {pose, pose};
}

// 각 포즈를 -100 ~ 100 사이의 논리적인 위치로 변환 (서보 각도 값 아님 XXX)
// -100 = 아래쪽 끝, 0 = 중립, 100 = 가장 앞으로 세운 상태
int8_t getLogicalPosition(EarPose pose) {
    switch(pose) {
        case EarPose::Backward:
            return -80;

        case EarPose::Drooped:
            return -100;

        case EarPose::Tilted:
            return -40;

        case EarPose::Relaxed:
            return -20;

        case EarPose::Neutral:
            return 0;

        case EarPose::Perked:
            return 100;

        default:
            return 0;
    }
}
