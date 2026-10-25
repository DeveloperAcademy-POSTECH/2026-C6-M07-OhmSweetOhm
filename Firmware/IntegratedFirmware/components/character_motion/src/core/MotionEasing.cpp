#include "core/MotionEasing.h"

float applyMotionEasing(
    float progress,
    MotionEasing easing
) {
    if (progress < 0.0f) {
        progress = 0.0f;
    }

    if (progress > 1.0f) {
        progress = 1.0f;
    }

    switch (easing) {
        case MotionEasing::EaseInOut:
            // Smoothstep
            return
                progress *
                progress *
                (
                    3.0f -
                    2.0f * progress
                );

        case MotionEasing::Linear:
        default:
            return progress;
    }
}