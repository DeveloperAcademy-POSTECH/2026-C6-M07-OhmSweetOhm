#pragma once

#include <stdint.h>

namespace EarCalibration {

uint8_t toServoAngle(
    uint8_t logicalAngle,
    bool mirrored
);

}
