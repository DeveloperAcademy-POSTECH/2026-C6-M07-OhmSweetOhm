#include "arm/ArmCalibration.h"
#include "config/AppConfig.h"
#include <algorithm>

namespace ArmCalibration {

namespace {
uint8_t clampServoAngle(
    int angle
) {
    if (angle < 0) {
        return 0;
    }

    if (angle > 180) {
        return 180;
    }

    return static_cast<uint8_t>(angle);
}

}  // namespace

const ArmJointCalibration LEFT_SHOULDER = {
    AppConfig::SERVO_MAX_ANGLE,         // 앱 0도 -> 서보 180도
    AppConfig::SHOULDER_SERVO_CENTER_ANGLE,  // 앱 90도 -> 서보 90도
    0                                   // 앱 180도 -> 서보 0도
};

const ArmJointCalibration LEFT_ARM = {
    AppConfig::LEFT_ARM_SERVO_MAX_ANGLE,     // 논리 0도: 실제 90도(아래)
    AppConfig::LEFT_ARM_SERVO_CENTER_ANGLE,  // 기존 90도 기준 서보 캘리브레이션 값
    AppConfig::LEFT_ARM_SERVO_MIN_ANGLE      // 논리 60도: 실제 30도(제한 끝)
};

const ArmJointCalibration RIGHT_SHOULDER = {
    0,                                  // 거울 배치: 앱 0도 -> 서보 0도
    AppConfig::SHOULDER_SERVO_CENTER_ANGLE,  // 앱 90도 -> 서보 90도
    AppConfig::SERVO_MAX_ANGLE          // 앱 180도 -> 서보 180도
};

const ArmJointCalibration RIGHT_ARM = {
    AppConfig::RIGHT_ARM_SERVO_MIN_ANGLE,     // 논리 0도: 실제 90도(아래)
    AppConfig::RIGHT_ARM_SERVO_CENTER_ANGLE,  // 기존 90도 기준 서보 캘리브레이션 값
    AppConfig::RIGHT_ARM_SERVO_MAX_ANGLE      // 논리 60도: 실제 150도(제한 끝)
};

const ArmJointCalibration& getCalibration(
    ArmJoint joint
) {
    switch (joint) {
        case ArmJoint::LeftShoulder:
            return LEFT_SHOULDER;

        case ArmJoint::LeftArm:
            return LEFT_ARM;

        case ArmJoint::RightShoulder:
            return RIGHT_SHOULDER;

        case ArmJoint::RightArm:
            return RIGHT_ARM;

    }

    // 유효하지 않은 값이 들어왔을 때의 안전한 기본 반환값
    return LEFT_SHOULDER;
}

uint8_t toServoAngle(
    uint8_t appDegrees,
    const ArmJointCalibration& calibration
) {
    const int angle = std::clamp(static_cast<int>(appDegrees), 0, 180);
    const int servoAngle = angle <= 90
        ? calibration.servoAngleAt0 +
            angle * (static_cast<int>(calibration.servoAngleAt90) -
                calibration.servoAngleAt0) / 90
        : calibration.servoAngleAt90 +
            (angle - 90) * (static_cast<int>(calibration.servoAngleAt180) -
                calibration.servoAngleAt90) / 90;
    return clampServoAngle(servoAngle);
}

uint8_t toServoAngle(
    uint8_t appDegrees,
    ArmJoint joint
) {
    if (joint == ArmJoint::LeftArm) {
        const auto& calibration = LEFT_ARM;
        const int angle = std::clamp(static_cast<int>(appDegrees), 0, 60);
        const uint8_t servoAngle = clampServoAngle(
            calibration.servoAngleAt0 + angle *
            (static_cast<int>(calibration.servoAngleAt180) - calibration.servoAngleAt0) / 60
        );
        return std::clamp<uint8_t>(
            servoAngle,
            AppConfig::LEFT_ARM_SERVO_MIN_ANGLE,
            AppConfig::LEFT_ARM_SERVO_MAX_ANGLE
        );
    }
    if (joint == ArmJoint::RightArm) {
        const auto& calibration = RIGHT_ARM;
        const int angle = std::clamp(static_cast<int>(appDegrees), 0, 60);
        const uint8_t servoAngle = clampServoAngle(
            calibration.servoAngleAt0 + angle *
            (static_cast<int>(calibration.servoAngleAt180) - calibration.servoAngleAt0) / 60
        );
        return std::clamp<uint8_t>(
            servoAngle,
            AppConfig::RIGHT_ARM_SERVO_MIN_ANGLE,
            AppConfig::RIGHT_ARM_SERVO_MAX_ANGLE
        );
    }
    return toServoAngle(appDegrees, getCalibration(joint));
}

}
