#include "leg/LegMotion.h"

#include "core/CharacterMotionTiming.h"

namespace {

template <typename T, std::size_t N>
constexpr std::size_t arraySize(const T (&)[N]) {
    return N;
}

namespace timing = CharacterMotionTiming::Leg;

// 귀가 올라가는 동안 무릎을 완전히 편다. 시작 자세의 허용 오차를 포함해도
// 초당 35도 제한을 지키도록 선형으로 이동하고, 복귀는 더 천천히 진행한다.
const LegKeyFrame surprisedFrames[] = {
    {LegPoses::Surprised, timing::surprised[0].moveMs,
     timing::surprised[0].holdMs, MotionEasing::Linear},
    {LegPoses::Neutral, timing::surprised[1].moveMs,
     timing::surprised[1].holdMs, MotionEasing::EaseInOut},
};

// 귀가 내려가는 1800 ms 동안 무릎을 굽히고 1000 ms 동안 자세를 유지한다.
// 500 ms 만에 복귀하면 관절 속도 제한인 초당 35도를 넘으므로 1800 ms에 걸쳐 복귀한다.
const LegKeyFrame disappointedFrames[] = {
    {LegPoses::Disappointed, timing::disappointed[0].moveMs,
     timing::disappointed[0].holdMs, MotionEasing::EaseInOut},
    {LegPoses::Neutral, timing::disappointed[1].moveMs,
     timing::disappointed[1].holdMs, MotionEasing::EaseInOut},
};

const LegKeyFrame neutralFrames[] = {
    {LegPoses::Neutral, timing::neutral[0].moveMs,
     timing::neutral[0].holdMs, MotionEasing::EaseInOut},
};

static_assert(arraySize(disappointedFrames) == arraySize(timing::disappointed),
              "Leg disappointed frame count mismatch");
static_assert(arraySize(surprisedFrames) == arraySize(timing::surprised),
              "Leg surprised frame count mismatch");
static_assert(arraySize(neutralFrames) == arraySize(timing::neutral),
              "Leg neutral frame count mismatch");

const LegMotion disappointedMotion{disappointedFrames, arraySize(disappointedFrames)};
const LegMotion surprisedMotion{surprisedFrames, arraySize(surprisedFrames)};
const LegMotion neutralMotion{neutralFrames, arraySize(neutralFrames)};

}  // namespace

const LegMotion& getLegMotion(Emotion emotion) {
    switch (emotion) {
        case Emotion::Disappointed:
            return disappointedMotion;
        case Emotion::Surprised:
            return surprisedMotion;
        default:
            return neutralMotion;
    }
}

const LegMotion& getLegActionMotion(CharacterAction) {
    return neutralMotion;
}
