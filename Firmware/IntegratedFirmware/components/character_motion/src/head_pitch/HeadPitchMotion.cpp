#include "head_pitch/HeadPitchMotion.h"

#include "core/CharacterMotionTiming.h"

namespace {

namespace timing = CharacterMotionTiming::HeadPitch;

template <typename T, size_t N>
constexpr size_t arraySize(const T (&)[N]) {
    return N;
}

using namespace HeadPitchPoses;

const HeadPitchKeyFrame idleFrames[] = {
    {Neutral, timing::idle[0].moveMs, timing::idle[0].holdMs, MotionEasing::EaseInOut},
};

// 고개를 두 번 가볍게 끄덕입니다.
const HeadPitchKeyFrame greetingFrames[] = {
    {PositiveMedium, timing::greeting[0].moveMs, timing::greeting[0].holdMs, MotionEasing::EaseInOut},
    {NegativeLimit, timing::greeting[1].moveMs, timing::greeting[1].holdMs, MotionEasing::EaseInOut},
    {PositiveMedium, timing::greeting[2].moveMs, timing::greeting[2].holdMs, MotionEasing::EaseInOut},
    {NegativeLimit, timing::greeting[3].moveMs, timing::greeting[3].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::greeting[4].moveMs, timing::greeting[4].holdMs, MotionEasing::EaseInOut},
};

// 짧고 경쾌하게 두 방향으로 움직입니다.
const HeadPitchKeyFrame happyFrames[] = {
    {NegativeLimit, timing::happy[0].moveMs, timing::happy[0].holdMs, MotionEasing::EaseInOut},
    {PositiveMedium, timing::happy[1].moveMs, timing::happy[1].holdMs, MotionEasing::EaseInOut},
    {NegativeLimit, timing::happy[2].moveMs, timing::happy[2].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::happy[3].moveMs, timing::happy[3].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame surprisedFrames[] = {
    {NegativeLimit, timing::surprised[0].moveMs, timing::surprised[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::surprised[1].moveMs, timing::surprised[1].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame questionedFrames[] = {
    {PositiveSmall, timing::questioned[0].moveMs, timing::questioned[0].holdMs, MotionEasing::EaseInOut},
    {PositiveSmall, timing::questioned[1].moveMs, timing::questioned[1].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::questioned[2].moveMs, timing::questioned[2].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame disappointedFrames[] = {
    {PositiveLimit, timing::disappointed[0].moveMs, timing::disappointed[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::disappointed[1].moveMs, timing::disappointed[1].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame angryFrames[] = {
    {PositiveMedium, timing::angry[0].moveMs, timing::angry[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::angry[1].moveMs, timing::angry[1].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame offerHandFrames[] = {
    {Neutral, timing::offerHand[0].moveMs, timing::offerHand[0].holdMs, MotionEasing::EaseInOut},
    {PositiveSmall, timing::offerHand[1].moveMs, timing::offerHand[1].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::offerHand[2].moveMs, timing::offerHand[2].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame dizzyFrames[] = {
    {Neutral, timing::dizzy[0].moveMs, timing::dizzy[0].holdMs, MotionEasing::EaseInOut},
};

static_assert(arraySize(idleFrames) == arraySize(timing::idle), "Head pitch idle frame count mismatch");
static_assert(arraySize(greetingFrames) == arraySize(timing::greeting), "Head pitch greeting frame count mismatch");
static_assert(arraySize(happyFrames) == arraySize(timing::happy), "Head pitch happy frame count mismatch");
static_assert(arraySize(surprisedFrames) == arraySize(timing::surprised), "Head pitch surprised frame count mismatch");
static_assert(arraySize(questionedFrames) == arraySize(timing::questioned), "Head pitch questioned frame count mismatch");
static_assert(arraySize(disappointedFrames) == arraySize(timing::disappointed), "Head pitch disappointed frame count mismatch");
static_assert(arraySize(angryFrames) == arraySize(timing::angry), "Head pitch angry frame count mismatch");
static_assert(arraySize(offerHandFrames) == arraySize(timing::offerHand), "Head pitch offerHand frame count mismatch");
static_assert(arraySize(dizzyFrames) == arraySize(timing::dizzy), "Head pitch dizzy frame count mismatch");

const HeadPitchMotion idleMotion {idleFrames, arraySize(idleFrames)};
const HeadPitchMotion greetingMotion {greetingFrames, arraySize(greetingFrames)};
const HeadPitchMotion happyMotion {happyFrames, arraySize(happyFrames)};
const HeadPitchMotion surprisedMotion {surprisedFrames, arraySize(surprisedFrames)};
const HeadPitchMotion questionedMotion {questionedFrames, arraySize(questionedFrames)};
const HeadPitchMotion disappointedMotion {disappointedFrames, arraySize(disappointedFrames)};
const HeadPitchMotion angryMotion {angryFrames, arraySize(angryFrames)};
const HeadPitchMotion offerHandMotion {offerHandFrames, arraySize(offerHandFrames)};
const HeadPitchMotion dizzyMotion {dizzyFrames, arraySize(dizzyFrames)};

}  // namespace

const HeadPitchMotion& getHeadPitchMotion(Emotion emotion) {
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

const HeadPitchMotion& getHeadPitchActionMotion(CharacterAction action) {
    switch (action) {
        case CharacterAction::OfferHand:
            return offerHandMotion;
        case CharacterAction::Dizzy:
            return dizzyMotion;
    }

    return idleMotion;
}
