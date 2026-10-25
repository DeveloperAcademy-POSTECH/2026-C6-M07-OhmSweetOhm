#include "ear/EarCalibration.h"

namespace EarCalibration {

const ServoCalibration LEFT = {
    170,  // Drooped
    120,  // Neutral
    90,   // Perked
    false // Reserved
};

const ServoCalibration RIGHT = {
    10,  // Drooped
    60,  // Neutral
    90,   // Perked
    false // Reserved
};

uint8_t toServoAngle(
    int8_t logicalPosition,
    const ServoCalibration& calibration
) {
    int position =
        static_cast<int>(logicalPosition);

    if (position < -100) {
        position = -100;
    }

    if (position > 100) {
        position = 100;
    }

    int angle;

    if (position < 0) {
        int backward =
            static_cast<int>(
                calibration.backwardAngle
            );

        int neutral =
            static_cast<int>(
                calibration.neutralAngle
            );

        angle =
            neutral +
            position *
                (neutral - backward) /
                100;
    } else {
        int neutral =
            static_cast<int>(
                calibration.neutralAngle
            );

        int perked =
            static_cast<int>(
                calibration.perkedAngle
            );

        angle =
            neutral +
            position *
                (perked - neutral) /
                100;
    }

    if (angle < 0) {
        angle = 0;
    }

    if (angle > 180) {
        angle = 180;
    }

    return static_cast<uint8_t>(angle);
}

}
