#include "arm/ArmMotion.h"
#include "core/CharacterMotionTiming.h"

namespace {

namespace timing = CharacterMotionTiming::Arm;

template <typename T, size_t N>
constexpr size_t arraySize(const T (&)[N]) {
    return N;
}

// 기준 자세에서 양쪽 팔의 같은 관절을 움직여 떨림을 만든다.
ArmKeyFrame tremble(
    const ArmPose& pose,
    CharacterMotionTiming::Beat beat,
    MotionEasing easing,
    int8_t shoulderOffset,
    int8_t armOffset,
    uint16_t intervalMs,
    uint16_t delayMs,
    uint16_t durationMs
) {
    return {pose, beat.moveMs, beat.holdMs, easing,
        {shoulderOffset, armOffset, intervalMs, delayMs, durationMs}};
}

const ArmKeyFrame idleFrames[] = {
    {ArmPoses::Neutral, timing::idle[0].moveMs, timing::idle[0].holdMs, MotionEasing::EaseInOut},
};

// 왼팔을 들고 팔 관절을 두 번 흔든다.
const ArmKeyFrame greetingFrames[] = {
    {ArmPoses::LeftRaised, timing::greeting[0].moveMs, timing::greeting[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::leftWaveIn, timing::greeting[1].moveMs, timing::greeting[1].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::greeting[2].moveMs, timing::greeting[2].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::leftWaveIn, timing::greeting[3].moveMs, timing::greeting[3].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::greeting[4].moveMs, timing::greeting[4].holdMs, MotionEasing::EaseInOut},
};

// 왼팔과 오른팔을 번갈아 들어 교차하며 춤추듯 움직인다.
const ArmKeyFrame happyFrames[] = {
    {ArmPoses::LeftRaised, timing::happy[0].moveMs, timing::happy[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::happy[1].moveMs, timing::happy[1].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::happy[2].moveMs, timing::happy[2].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::happy[3].moveMs, timing::happy[3].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 벌린 뒤 잠시 멈추고 팔 관절을 떤다.
const ArmKeyFrame surprisedFrames[] = {
    tremble(ArmPoses::Opened, timing::surprised[0], MotionEasing::EaseInOut, 0, 10, 60, 1000, 370),
    {ArmPoses::Neutral, timing::surprised[1].moveMs, timing::surprised[1].holdMs, MotionEasing::EaseInOut},
};

// 왼팔만 살짝 들고 궁금한 자세로 유지한다.
const ArmKeyFrame questionedFrames[] = {
    {ArmPoses::Opened, timing::questioned[0].moveMs, timing::questioned[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::questioned[1].moveMs, timing::questioned[1].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 들었다가 천천히 처뜨린다.
const ArmKeyFrame disappointedFrames[] = {
    {ArmPoses::Drooped, timing::disappointed[0].moveMs, timing::disappointed[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::disappointed[1].moveMs, timing::disappointed[1].holdMs, MotionEasing::EaseInOut},
};

// 양팔을 몸쪽으로 당긴 뒤 작고 빠르게 떤다.
const ArmKeyFrame angryFrames[] = {
    tremble(ArmPoses::Tucked, timing::angry[0], MotionEasing::EaseInOut, -5, -3, 60, 100, 480),
    {ArmPoses::Neutral, timing::angry[1].moveMs, timing::angry[1].holdMs, MotionEasing::EaseInOut},
};

// 손을 내밀고 기다린 뒤 부드럽게 원래 자세로 돌아온다.
const ArmKeyFrame offerHandFrames[] = {
    {ArmPoses::offerHand, timing::offerHand[0].moveMs, timing::offerHand[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::offerHand[1].moveMs, timing::offerHand[1].holdMs, MotionEasing::EaseInOut},
};

// 양팔 버둥버둥 허우적거린다.
const ArmKeyFrame dizzyFrames[] = {
    {ArmPoses::leftArmRaised, timing::dizzy[0].moveMs, timing::dizzy[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::rightArmRaised, timing::dizzy[1].moveMs, timing::dizzy[1].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::leftArmRaised, timing::dizzy[2].moveMs, timing::dizzy[2].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::rightArmRaised, timing::dizzy[3].moveMs, timing::dizzy[3].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::leftArmRaised, timing::dizzy[4].moveMs, timing::dizzy[4].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::rightArmRaised, timing::dizzy[5].moveMs, timing::dizzy[5].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::dizzy[6].moveMs, timing::dizzy[6].holdMs, MotionEasing::EaseInOut},
};

const ArmKeyFrame danceFrames[] = {
    {ArmPoses::LeftRaised, timing::dance[0].moveMs, timing::dance[0].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::dance[1].moveMs, timing::dance[1].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Opened, timing::dance[2].moveMs, timing::dance[2].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::dance[3].moveMs, timing::dance[3].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::dance[4].moveMs, timing::dance[4].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::dance[5].moveMs, timing::dance[5].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Opened, timing::dance[6].moveMs, timing::dance[6].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::dance[7].moveMs, timing::dance[7].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::dance[8].moveMs, timing::dance[8].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::dance[9].moveMs, timing::dance[9].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Opened, timing::dance[10].moveMs, timing::dance[10].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::dance[11].moveMs, timing::dance[11].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::dance[12].moveMs, timing::dance[12].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::LeftRaised, timing::dance[13].moveMs, timing::dance[13].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Opened, timing::dance[14].moveMs, timing::dance[14].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::RightRaised, timing::dance[15].moveMs, timing::dance[15].holdMs, MotionEasing::EaseInOut},
    {ArmPoses::Neutral, timing::dance[16].moveMs, timing::dance[16].holdMs, MotionEasing::EaseInOut},
};

static_assert(arraySize(idleFrames) == arraySize(timing::idle), "Arm idle frame count mismatch");
static_assert(arraySize(greetingFrames) == arraySize(timing::greeting), "Arm greeting frame count mismatch");
static_assert(arraySize(happyFrames) == arraySize(timing::happy), "Arm happy frame count mismatch");
static_assert(arraySize(surprisedFrames) == arraySize(timing::surprised), "Arm surprised frame count mismatch");
static_assert(arraySize(questionedFrames) == arraySize(timing::questioned), "Arm questioned frame count mismatch");
static_assert(arraySize(disappointedFrames) == arraySize(timing::disappointed), "Arm disappointed frame count mismatch");
static_assert(arraySize(angryFrames) == arraySize(timing::angry), "Arm angry frame count mismatch");
static_assert(arraySize(offerHandFrames) == arraySize(timing::offerHand), "Arm offerHand frame count mismatch");
static_assert(arraySize(dizzyFrames) == arraySize(timing::dizzy), "Arm dizzy frame count mismatch");
static_assert(arraySize(danceFrames) == arraySize(timing::dance), "Arm dance frame count mismatch");

const ArmMotion idleMotion {idleFrames, arraySize(idleFrames)};
const ArmMotion greetingMotion {greetingFrames, arraySize(greetingFrames)};
const ArmMotion happyMotion {happyFrames, arraySize(happyFrames)};
const ArmMotion surprisedMotion {surprisedFrames, arraySize(surprisedFrames)};
const ArmMotion questionedMotion {questionedFrames, arraySize(questionedFrames)};
const ArmMotion disappointedMotion {disappointedFrames, arraySize(disappointedFrames)};
const ArmMotion angryMotion {angryFrames, arraySize(angryFrames)};
const ArmMotion offerHandMotion {offerHandFrames, arraySize(offerHandFrames)};
const ArmMotion dizzyMotion {dizzyFrames, arraySize(dizzyFrames)};
const ArmMotion danceMotion {danceFrames, arraySize(danceFrames)};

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

const ArmMotion& getArmActionMotion(CharacterAction action) {
    switch (action) {
        case CharacterAction::OfferHand:
            return offerHandMotion;
        case CharacterAction::Dizzy:
            return dizzyMotion;
        case CharacterAction::Nod:
            return idleMotion;
        case CharacterAction::Dance:
            return danceMotion;
    }

    return idleMotion;
}
