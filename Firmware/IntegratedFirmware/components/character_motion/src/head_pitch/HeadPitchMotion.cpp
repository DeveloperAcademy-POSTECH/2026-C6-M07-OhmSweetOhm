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

const HeadPitchKeyFrame greetingFrames[] = {
    {Neutral, timing::greeting[0].moveMs, timing::greeting[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::greeting[1].moveMs, timing::greeting[1].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::greeting[2].moveMs, timing::greeting[2].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::greeting[3].moveMs, timing::greeting[3].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::greeting[4].moveMs, timing::greeting[4].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame happyFrames[] = {
    {Neutral, timing::happy[0].moveMs, timing::happy[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::happy[1].moveMs, timing::happy[1].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::happy[2].moveMs, timing::happy[2].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::happy[3].moveMs, timing::happy[3].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame surprisedFrames[] = {
    {PositiveLimit, timing::surprised[0].moveMs, timing::surprised[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::surprised[1].moveMs, timing::surprised[1].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame questionedFrames[] = {
    {Neutral, timing::questioned[0].moveMs, timing::questioned[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::questioned[1].moveMs, timing::questioned[1].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::questioned[2].moveMs, timing::questioned[2].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame disappointedFrames[] = {
    {NegativeLimit, timing::disappointed[0].moveMs, timing::disappointed[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::disappointed[1].moveMs, timing::disappointed[1].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame angryFrames[] = {
    {NegativeLimit, timing::angry[0].moveMs, timing::angry[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::angry[1].moveMs, timing::angry[1].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame offerHandFrames[] = {
    {Neutral, timing::offerHand[0].moveMs, timing::offerHand[0].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::offerHand[1].moveMs, timing::offerHand[1].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::offerHand[2].moveMs, timing::offerHand[2].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame dizzyFrames[] = {
    {Neutral, timing::dizzy[0].moveMs, timing::dizzy[0].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame noddingFrames[] = {
    {{-4}, timing::nodding[0].moveMs, timing::nodding[0].holdMs, MotionEasing::EaseInOut},
    {{+6}, timing::nodding[1].moveMs, timing::nodding[1].holdMs, MotionEasing::EaseInOut},
    {{-4}, timing::nodding[2].moveMs, timing::nodding[2].holdMs, MotionEasing::EaseInOut},
    {{+6}, timing::nodding[3].moveMs, timing::nodding[3].holdMs, MotionEasing::EaseInOut},
    {Neutral, timing::nodding[4].moveMs, timing::nodding[4].holdMs, MotionEasing::EaseInOut},
};

const HeadPitchKeyFrame danceFrames[] = {
    {{-4}, timing::dance[0].moveMs, timing::dance[0].holdMs, MotionEasing::EaseInOut},
    {{+4}, timing::dance[1].moveMs, timing::dance[1].holdMs, MotionEasing::EaseInOut},
    {{+0}, timing::dance[2].moveMs, timing::dance[2].holdMs, MotionEasing::EaseInOut},
    {{-5}, timing::dance[3].moveMs, timing::dance[3].holdMs, MotionEasing::EaseInOut},
    {{+5}, timing::dance[4].moveMs, timing::dance[4].holdMs, MotionEasing::EaseInOut},
    {{-4}, timing::dance[5].moveMs, timing::dance[5].holdMs, MotionEasing::EaseInOut},
    {{+4}, timing::dance[6].moveMs, timing::dance[6].holdMs, MotionEasing::EaseInOut},
    {{+0}, timing::dance[7].moveMs, timing::dance[7].holdMs, MotionEasing::EaseInOut},
    {{-5}, timing::dance[8].moveMs, timing::dance[8].holdMs, MotionEasing::EaseInOut},
    {{+5}, timing::dance[9].moveMs, timing::dance[9].holdMs, MotionEasing::EaseInOut},
    {{-4}, timing::dance[10].moveMs, timing::dance[10].holdMs, MotionEasing::EaseInOut},
    {{+4}, timing::dance[11].moveMs, timing::dance[11].holdMs, MotionEasing::EaseInOut},
    {{+0}, timing::dance[12].moveMs, timing::dance[12].holdMs, MotionEasing::EaseInOut},
    {{-5}, timing::dance[13].moveMs, timing::dance[13].holdMs, MotionEasing::EaseInOut},
    {{+5}, timing::dance[14].moveMs, timing::dance[14].holdMs, MotionEasing::EaseInOut},
    {{+0}, timing::dance[15].moveMs, timing::dance[15].holdMs, MotionEasing::EaseInOut},
    {{+0}, timing::dance[16].moveMs, timing::dance[16].holdMs, MotionEasing::EaseInOut},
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
static_assert(arraySize(noddingFrames) == arraySize(timing::nodding), "Head pitch nodding frame count mismatch");
static_assert(arraySize(danceFrames) == arraySize(timing::dance), "Head pitch dance frame count mismatch");

const HeadPitchMotion idleMotion {idleFrames, arraySize(idleFrames)};
const HeadPitchMotion greetingMotion {greetingFrames, arraySize(greetingFrames)};
const HeadPitchMotion happyMotion {happyFrames, arraySize(happyFrames)};
const HeadPitchMotion surprisedMotion {surprisedFrames, arraySize(surprisedFrames)};
const HeadPitchMotion questionedMotion {questionedFrames, arraySize(questionedFrames)};
const HeadPitchMotion disappointedMotion {disappointedFrames, arraySize(disappointedFrames)};
const HeadPitchMotion angryMotion {angryFrames, arraySize(angryFrames)};
const HeadPitchMotion offerHandMotion {offerHandFrames, arraySize(offerHandFrames)};
const HeadPitchMotion dizzyMotion {dizzyFrames, arraySize(dizzyFrames)};
const HeadPitchMotion noddingMotion {noddingFrames, arraySize(noddingFrames)};
const HeadPitchMotion danceMotion {danceFrames, arraySize(danceFrames)};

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
        case CharacterAction::Nod:
            return noddingMotion;
        case CharacterAction::Dance:
            return danceMotion;
    }

    return idleMotion;
}

const HeadPitchMotion& getHeadPitchNoddingMotion() {
    return noddingMotion;
}
