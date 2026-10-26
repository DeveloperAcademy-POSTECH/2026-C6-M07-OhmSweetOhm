#pragma once

#include <stdint.h>

// 귀/팔은 iOS의 닫힌 눈 포즈 공개 시점에 시작한다. 총 길이는
// OSOEyeMotionSpec의 전체 길이 - 눈 닫기/유지 시간과 일치한다.
// 마지막 455ms는 눈의 neutral 복귀와 공유한다.
namespace CharacterMotionTiming {

struct Beat {
    uint16_t moveMs;
    uint16_t holdMs;
};

constexpr Beat idle[] = {{200, 0}};
constexpr Beat greeting[] = {
    {450, 100}, {180, 100}, {180, 100}, {180, 560}, {455, 0}
};
constexpr Beat happy[] = {
    {350, 100}, {180, 50}, {180, 990}, {455, 0}
};
constexpr Beat surprised[] = {{250, 1450}, {455, 0}};
constexpr Beat questioned[] = {{350, 4525}, {455, 0}};
constexpr Beat disappointed[] = {
    {300, 250}, {1400, 1105}, {455, 0}
};
constexpr Beat angry[] = {
    {150, 100}, {60, 0}, {60, 0}, {60, 0}, {60, 1855}, {455, 0}
};

}  // namespace CharacterMotionTiming
