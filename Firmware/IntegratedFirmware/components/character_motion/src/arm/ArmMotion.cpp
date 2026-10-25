#include "arm/ArmMotion.h"
#include "core/CharacterMotionTiming.h"

namespace {

namespace timing = CharacterMotionTiming::Arm;

template <typename T, size_t N>
constexpr size_t arraySize(const T (&)[N]) {
    return N;
}

// 왼팔을 든 채 팔 관절을 움직여 흔드는 자세
const ArmPose leftWaveIn = {
    150, 35,
    0, 0
};

// 양팔을 몸쪽으로 당긴 채 떨리는 중간 자세
const ArmPose angryTremble = {
    40, 20,
    40, 20
};

const ArmKeyFrame idleFrames[] = {
    {ArmPoses::Neutral, timing::idle[0].moveMs, timing::idle[0].holdMs, MotionEasing::EaseInOut},
};

// 왼팔을 들고 팔 관절을 두 번 흔든다.
const ArmKeyFrame greetingFrames[] = {
    {ArmPoses::LeftRaised, timing::greeting[0].moveMs, timing::greeting[0].holdMs, MotionEasing::EaseInOut},
    {leftWaveIn, timing::greeting[1].moveMs, timing::greeting[1].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::greeting[2].moveMs, timing::greeting[2].holdMs, MotionEasing::EaseInOut},
    {leftWaveIn, timing::greeting[3].moveMs, timing::greeting[3].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::greeting[4].moveMs, timing::greeting[4].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 위로 두 번 통통 튀듯 움직인다.
const ArmKeyFrame happyFrames[] = {
    {ArmPoses::Raised, timing::happy[0].moveMs, timing::happy[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::HalfRaised, timing::happy[1].moveMs, timing::happy[1].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Raised, timing::happy[2].moveMs, timing::happy[2].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::happy[3].moveMs, timing::happy[3].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 벌린 뒤 그 자세로 멈춘다.
const ArmKeyFrame surprisedFrames[] = {
    {ArmPoses::Opened, timing::surprised[0].moveMs, timing::surprised[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::surprised[1].moveMs, timing::surprised[1].holdMs, MotionEasing::EaseInOut},
};

// 왼팔만 살짝 들고 궁금한 자세로 유지한다.
const ArmKeyFrame questionedFrames[] = {
    {{125, 0, 0, 0}, timing::questioned[0].moveMs, timing::questioned[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::questioned[1].moveMs, timing::questioned[1].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 들었다가 천천히 처뜨린다.
const ArmKeyFrame disappointedFrames[] = {
    {ArmPoses::Drooped, timing::disappointed[0].moveMs, timing::disappointed[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::disappointed[1].moveMs, timing::disappointed[1].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 몸쪽으로 당긴 뒤 작고 빠르게 떤다.
const ArmKeyFrame angryFrames[] = {
    {ArmPoses::Tucked, timing::angry[0].moveMs, timing::angry[0].holdMs, MotionEasing::EaseInOut},
    {angryTremble, timing::angry[1].moveMs, timing::angry[1].holdMs, MotionEasing::Linear},
    {ArmPoses::Tucked, timing::angry[2].moveMs, timing::angry[2].holdMs, MotionEasing::Linear},
    {angryTremble, timing::angry[3].moveMs, timing::angry[3].holdMs, MotionEasing::Linear},
    {ArmPoses::Tucked, timing::angry[4].moveMs, timing::angry[4].holdMs, MotionEasing::Linear},
    {angryTremble, timing::angry[5].moveMs, timing::angry[5].holdMs, MotionEasing::Linear},
    {ArmPoses::Tucked, timing::angry[6].moveMs, timing::angry[6].holdMs, MotionEasing::Linear},
    {angryTremble, timing::angry[7].moveMs, timing::angry[7].holdMs, MotionEasing::Linear},
    {ArmPoses::Tucked, timing::angry[8].moveMs, timing::angry[8].holdMs, MotionEasing::Linear},
    {ArmPoses::Neutral, timing::angry[9].moveMs, timing::angry[9].holdMs, MotionEasing::EaseInOut},
};

static_assert(arraySize(idleFrames) == arraySize(timing::idle), "Arm idle frame count mismatch");
static_assert(arraySize(greetingFrames) == arraySize(timing::greeting), "Arm greeting frame count mismatch");
static_assert(arraySize(happyFrames) == arraySize(timing::happy), "Arm happy frame count mismatch");
static_assert(arraySize(surprisedFrames) == arraySize(timing::surprised), "Arm surprised frame count mismatch");
static_assert(arraySize(questionedFrames) == arraySize(timing::questioned), "Arm questioned frame count mismatch");
static_assert(arraySize(disappointedFrames) == arraySize(timing::disappointed), "Arm disappointed frame count mismatch");
static_assert(arraySize(angryFrames) == arraySize(timing::angry), "Arm angry frame count mismatch");

const ArmMotion idleMotion {idleFrames, arraySize(idleFrames)};
const ArmMotion greetingMotion {greetingFrames, arraySize(greetingFrames)};
const ArmMotion happyMotion {happyFrames, arraySize(happyFrames)};
const ArmMotion surprisedMotion {surprisedFrames, arraySize(surprisedFrames)};
const ArmMotion questionedMotion {questionedFrames, arraySize(questionedFrames)};
const ArmMotion disappointedMotion {disappointedFrames, arraySize(disappointedFrames)};
const ArmMotion angryMotion {angryFrames, arraySize(angryFrames)};

}  // namespace

const ArmMotion& getArmMotion(Emotion emotion) {
    switch (emotion) {
        case Emotion::Greeting:
            return greetingMotion;
        case Emotion::Happy:
            return happyMotion;
        case Emotion::Surprised:
            return surprisedMotion;
        case Emotion::Questioned:
            return questionedMotion;
        case Emotion::Disappointed:
            return disappointedMotion;
        case Emotion::Angry:
            return angryMotion;
        case Emotion::Idle:
        default:
            return idleMotion;
    }
}
