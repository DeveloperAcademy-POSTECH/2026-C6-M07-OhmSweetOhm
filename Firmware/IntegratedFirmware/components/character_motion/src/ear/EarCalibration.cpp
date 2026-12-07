#include "ear/EarCalibration.h"
#include "config/AppConfig.h"

namespace EarCalibration {

uint8_t toServoAngle(
    uint8_t logicalAngle,
    bool mirrored
) {
    const int angle = logicalAngle > AppConfig::EAR_LOGICAL_MAX_ANGLE
        ? AppConfig::EAR_LOGICAL_MAX_ANGLE
        : logicalAngle;

    return static_cast<uint8_t>(
        mirrored ? AppConfig::EAR_SERVO_MIRROR_ANGLE - angle : angle
    );
}

}
