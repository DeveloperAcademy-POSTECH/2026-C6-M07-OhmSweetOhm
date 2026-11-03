#pragma once

#include <stdint.h>

enum class ArmJoint : uint8_t {
    LeftShoulder,
    LeftArm,
    RightShoulder,
    RightArm
};

// 하나의 관절에 대한 캘리브레이션 값
//
// appDegrees == 0
//     -> servoAngleAt0
//
// appDegrees == 90
//     -> servoAngleAt90
//
// appDegrees == 180
//     -> servoAngleAt180
struct ArmJointCalibration {
    uint8_t servoAngleAt0;
    uint8_t servoAngleAt90;
    uint8_t servoAngleAt180;
};

namespace ArmCalibration
{

// 어깨는 서보 0~180도를 사용한다.
// 팔 아래는 좌우 모두 90도이며, 왼팔은 30도, 오른팔은 150도 방향으로 움직인다.
extern const ArmJointCalibration LEFT_SHOULDER;
extern const ArmJointCalibration LEFT_ARM;
extern const ArmJointCalibration RIGHT_SHOULDER;
extern const ArmJointCalibration RIGHT_ARM;

// 관절 종류에 해당하는 캘리브레이션 반환
const ArmJointCalibration& getCalibration(
    ArmJoint joint
);

// 어깨는 0~180도, 팔 관절은 0~60도 논리 각도를 실제 서보 각도로 변환
uint8_t toServoAngle(
    uint8_t appDegrees,
    const ArmJointCalibration& calibration
);

// ArmJoint를 직접 전달하는 편의 함수
uint8_t toServoAngle(
    uint8_t appDegrees,
    ArmJoint joint
);

} // namespace ArmCalibration
