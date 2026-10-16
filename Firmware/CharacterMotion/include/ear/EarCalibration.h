#pragma once

#include <Arduino.h>

struct ServoCalibration {
    uint8_t backwardAngle;
    uint8_t neutralAngle;
    uint8_t perkedAngle;

    bool reserved;
};

namespace EarCalibration {

extern const ServoCalibration LEFT;
extern const ServoCalibration RIGHT;

uint8_t toServoAngle(
    int8_t logicalPosition,
    const ServoCalibration& calibration
);

}
