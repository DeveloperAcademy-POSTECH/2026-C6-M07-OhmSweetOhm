#pragma once

#include <stdint.h>

// 90도 정렬 위치를 기준으로 한 상대 각도입니다.
// 실제 위/아래 방향은 서보의 기구적 장착 방향에 따라 결정됩니다.
struct HeadPitchPose {
    int8_t offsetDegrees;
};

namespace HeadPitchPoses {

constexpr HeadPitchPose Neutral {0};
constexpr HeadPitchPose NegativeLimit {-5};
constexpr HeadPitchPose PositiveSmall {6};
constexpr HeadPitchPose PositiveMedium {12};
constexpr HeadPitchPose PositiveLimit {20};

}  // namespace HeadPitchPoses
