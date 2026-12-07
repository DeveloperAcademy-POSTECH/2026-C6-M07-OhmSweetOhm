#pragma once

#include <stdint.h>

// AppConfig::HEAD_PITCH_CENTER_ANGLE을 기준으로 한 상대 각도입니다.
// 실제 위/아래 방향은 서보의 기구적 장착 방향에 따라 결정됩니다.
struct HeadPitchPose {
    int8_t offsetDegrees;
};

namespace HeadPitchPoses {

constexpr HeadPitchPose Neutral {0};
constexpr HeadPitchPose NegativeLimit {-10};
constexpr HeadPitchPose PositiveLimit {11};

}  // namespace HeadPitchPoses
