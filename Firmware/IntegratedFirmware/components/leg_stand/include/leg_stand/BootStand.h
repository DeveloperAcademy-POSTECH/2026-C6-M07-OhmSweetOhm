#pragma once

#include "esp_err.h"

namespace tilt::leg_stand {

// Call after servo power has stabilized. Blocks while sending the transition.
// On success the servos retain the stand target and torque stays enabled.
esp_err_t standOnBoot();

}  // namespace tilt::leg_stand
