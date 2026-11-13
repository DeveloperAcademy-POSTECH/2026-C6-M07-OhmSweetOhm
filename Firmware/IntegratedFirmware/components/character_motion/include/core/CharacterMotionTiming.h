#pragma once

#include <stddef.h>
#include <stdint.h>

// 귀·팔·목은 모션별 총 길이를 맞추고, 다리는 관절 속도 제한에 맞춰 복귀 시간을 정한다.
namespace CharacterMotionTiming {

struct Beat {
    uint16_t moveMs;
    uint16_t holdMs;
};

namespace Ear {

constexpr Beat idle[] = {{200, 0}};
constexpr Beat greeting[] = {
    {450, 100}, {180, 100}, {180, 100}, {180, 100}, {500, 0}
};
constexpr Beat happy[] = {
    {450, 150}, {350, 150}, {350, 150}, {600, 0}
};
constexpr Beat surprised[] = {{350, 1270}, {400, 0}};
constexpr Beat questioned[] = {{350, 500}, {350, 500}, {400, 0}};
constexpr Beat disappointed[] = {{1800, 1000}, {500, 0}};
constexpr Beat angry[] = {
    {300, 100}, {60, 0}, {60, 0}, {60, 0}, {60, 440}, {400, 0}
};
constexpr Beat offerHand[] = {{1000, 100}, {200, 1000}, {400, 0}};
constexpr Beat dizzy[] = {{300, 1500}};
// Sixteen ~520 ms pulses and a 180 ms return match the 8.5 s music preview.
constexpr Beat dance[] = {
    {320, 200}, {320, 200}, {320, 200}, {320, 200},
    {320, 200}, {320, 200}, {320, 200}, {320, 200},
    {320, 200}, {320, 200}, {320, 200}, {320, 200},
    {320, 200}, {320, 200}, {320, 200}, {320, 200},
    {180, 0}
};

}  // namespace Ear

namespace Arm {

constexpr Beat idle[] = {{200, 0}};
constexpr Beat greeting[] = {
    {450, 100}, {180, 100}, {180, 100}, {180, 100}, {500, 0}
};
constexpr Beat happy[] = {
    {450, 150}, {350, 150}, {350, 150}, {600, 0}
};
constexpr Beat surprised[] = {{250, 1370}, {400, 0}};
constexpr Beat questioned[] = {{600, 1100}, {400, 0}};
constexpr Beat disappointed[] = {{1800, 1000}, {500, 0}};
constexpr Beat angry[] = {{300, 780}, {400, 0}};
constexpr Beat offerHand[] = {{300, 2000}, {400, 0}};
constexpr Beat dizzy[] = {{300,100}, {100, 100}, {100, 100}, {100, 100}, {100, 100}, {100, 100}, {400, 0}};
inline constexpr auto& dance = Ear::dance;

}  // namespace Arm

// 목 피치는 기존 귀·팔 박자를 재사용해 전체 감정 모션 길이를 맞춘다.
namespace HeadPitch {

inline constexpr auto& idle = Ear::idle;
inline constexpr auto& greeting = Ear::greeting;
inline constexpr auto& happy = Ear::happy;
constexpr Beat surprised[] = {{350, 1270}, {400, 0}};
inline constexpr auto& questioned = Ear::questioned;
inline constexpr auto& disappointed = Ear::disappointed;
inline constexpr auto& angry = Arm::angry;
inline constexpr auto& offerHand = Ear::offerHand;
inline constexpr auto& dizzy = Ear::dizzy;
inline constexpr auto& dance = Ear::dance;
constexpr Beat nodding[] = {{320, 60}, {360, 60}, {320, 60}, {360, 60}, {400, 0}};

}  // namespace HeadPitch

namespace Leg {

constexpr Beat neutral[] = {{1800, 0}};
constexpr Beat surprised[] = {{1250, 370}, {1800, 0}};
constexpr Beat disappointed[] = {{1800, 1000}, {1800, 0}};
inline constexpr auto& dance = Ear::dance;

}  // namespace Leg

template <size_t N>
constexpr uint32_t totalMs(const Beat (&beats)[N], size_t index = 0) {
    return index == N ? 0 :
        beats[index].moveMs + beats[index].holdMs + totalMs(beats, index + 1);
}

static_assert(totalMs(Ear::idle) == totalMs(Arm::idle), "Idle timing mismatch");
static_assert(totalMs(Ear::greeting) == totalMs(Arm::greeting), "Greeting timing mismatch");
static_assert(totalMs(Ear::happy) == totalMs(Arm::happy), "Happy timing mismatch");
static_assert(totalMs(Ear::surprised) == totalMs(Arm::surprised), "Surprised timing mismatch");
static_assert(totalMs(Ear::questioned) == totalMs(Arm::questioned), "Questioned timing mismatch");
static_assert(totalMs(Ear::disappointed) == totalMs(Arm::disappointed), "Disappointed timing mismatch");
static_assert(totalMs(Ear::angry) == totalMs(Arm::angry), "Angry timing mismatch");
static_assert(totalMs(Ear::offerHand) == totalMs(Arm::offerHand), "OfferHand timing mismatch");
static_assert(totalMs(Ear::dizzy) == totalMs(Arm::dizzy), "Dizzy timing mismatch");


static_assert(totalMs(Ear::idle) == totalMs(HeadPitch::idle), "Head pitch idle timing mismatch");
static_assert(totalMs(Ear::greeting) == totalMs(HeadPitch::greeting), "Head pitch greeting timing mismatch");
static_assert(totalMs(Ear::happy) == totalMs(HeadPitch::happy), "Head pitch happy timing mismatch");
static_assert(totalMs(Ear::surprised) == totalMs(HeadPitch::surprised), "Head pitch surprised timing mismatch");
static_assert(totalMs(Ear::questioned) == totalMs(HeadPitch::questioned), "Head pitch questioned timing mismatch");
static_assert(totalMs(Ear::disappointed) == totalMs(HeadPitch::disappointed), "Head pitch disappointed timing mismatch");
static_assert(totalMs(Ear::angry) == totalMs(HeadPitch::angry), "Head pitch angry timing mismatch");
static_assert(totalMs(Ear::offerHand) == totalMs(HeadPitch::offerHand), "Head pitch offerHand timing mismatch");
static_assert(totalMs(Ear::dizzy) == totalMs(HeadPitch::dizzy), "Head pitch dizzy timing mismatch");
static_assert(totalMs(Ear::dance) == 8500, "Dance duration must match the music preview");
static_assert(totalMs(Ear::dance) == totalMs(Arm::dance), "Dance arm timing mismatch");
static_assert(totalMs(Ear::dance) == totalMs(HeadPitch::dance), "Dance head timing mismatch");
static_assert(totalMs(Ear::dance) == totalMs(Leg::dance), "Dance leg timing mismatch");

static_assert(Leg::disappointed[0].moveMs == Ear::disappointed[0].moveMs,
              "Leg and ear disappointed descent timing mismatch");
static_assert(Leg::disappointed[0].holdMs == Ear::disappointed[0].holdMs,
              "Leg and ear disappointed hold timing mismatch");
static_assert(
    Leg::surprised[0].moveMs + Leg::surprised[0].holdMs ==
        Ear::surprised[0].moveMs + Ear::surprised[0].holdMs,
    "Leg and ear surprised return start timing mismatch"
);


}  // namespace CharacterMotionTiming
