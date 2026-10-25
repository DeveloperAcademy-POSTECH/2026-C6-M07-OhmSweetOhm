#pragma once

#include <stdint.h>

// 같은 감정의 귀와 팔 키프레임이 공유하는 전환 및 유지 시간.
namespace CharacterMotionTiming {

struct Beat {
    uint16_t moveMs;
    uint16_t holdMs;
};

constexpr Beat idle[] = {{200, 0}};
constexpr Beat greeting[] = {
    {450, 100}, {180, 100}, {180, 100}, {180, 100}, {500, 0}
};
constexpr Beat happy[] = {
    {350, 100}, {180, 50}, {180, 150}, {450, 0}
};
constexpr Beat surprised[] = {{250, 1000}, {400, 0}};
constexpr Beat questioned[] = {{350, 1000}, {400, 0}};
constexpr Beat disappointed[] = {{1800, 1000}, {500, 0}};
constexpr Beat earAngry[] = {
    {300, 100}, {60, 0}, {60, 0}, {60, 0}, {60, 440}, {400, 0}
};
constexpr Beat armAngry[] = {
    {300, 100}, {60, 0}, {60, 0}, {60, 0}, {60, 0},
    {60, 0}, {60, 0}, {60, 0}, {60, 200}, {400, 0}
};

}  // namespace CharacterMotionTiming
