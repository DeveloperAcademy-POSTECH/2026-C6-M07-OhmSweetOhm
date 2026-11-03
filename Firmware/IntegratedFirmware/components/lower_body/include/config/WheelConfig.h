#pragma once

namespace tilt::config::wheel {

// Percentage-point offset applied to the left wheel's duty magnitude.
// The right wheel is the reference. Positive increases left output in either
// direction; zero commands must bypass this offset and remain stopped.
inline constexpr int kLeftDutyTrimPp = 0;

// A positive logical wheel command means robot-forward. Set a sign to -1
// when that wheel's mounting/wiring requires the H-bridge direction inverted.
inline constexpr int kLeftDirectionSign = +1;
inline constexpr int kRightDirectionSign = +1;

static_assert(kLeftDutyTrimPp >= -100 && kLeftDutyTrimPp <= 100,
              "Left wheel duty trim must be between -100 and +100 pp");
static_assert(kLeftDirectionSign == +1 || kLeftDirectionSign == -1,
              "Left wheel direction sign must be +1 or -1");
static_assert(kRightDirectionSign == +1 || kRightDirectionSign == -1,
              "Right wheel direction sign must be +1 or -1");

}  // namespace tilt::config::wheel
