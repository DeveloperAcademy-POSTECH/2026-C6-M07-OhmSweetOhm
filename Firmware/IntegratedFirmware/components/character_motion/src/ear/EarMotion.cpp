#include "ear/EarMotion.h"
#include "core/CharacterMotionTiming.h"

namespace {

template <typename T, size_t N>
constexpr size_t arraySize(
    const T (&)[N]
) {
    return N;
}

namespace timing = CharacterMotionTiming::Ear;

// 목표 자세에 도착한 뒤, 유지 시간 동안 작은 폭으로 반복해서 움직인다.
constexpr EarKeyFrame tremble(
    EarPosePair pose,
    CharacterMotionTiming::Beat beat,
    EarEasing easing,
    uint8_t amplitude,
    uint16_t intervalMs,
    uint16_t delayMs = 0
) {
    return {pose, beat.moveMs, beat.holdMs, easing, {amplitude, intervalMs, delayMs}};
}

constexpr EarKeyFrame idleFrames[] = {
    {{EarPose::Neutral, EarPose::Neutral}, timing::idle[0].moveMs, timing::idle[0].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame greetingFrames[] = {
    {{EarPose::Relaxed, EarPose::Relaxed}, timing::greeting[0].moveMs, timing::greeting[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, timing::greeting[1].moveMs, timing::greeting[1].holdMs, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Relaxed}, timing::greeting[2].moveMs, timing::greeting[2].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, timing::greeting[3].moveMs, timing::greeting[3].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::greeting[4].moveMs, timing::greeting[4].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame happyFrames[] = {
    {{EarPose::Perked, EarPose::Perked}, timing::happy[0].moveMs, timing::happy[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Relaxed}, timing::happy[1].moveMs, timing::happy[1].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, timing::happy[2].moveMs, timing::happy[2].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::happy[3].moveMs, timing::happy[3].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame surprisedFrames[] = {
    tremble({EarPose::Perked, EarPose::Perked}, timing::surprised[0], EarEasing::EaseInOut, 8, 80, 640),
    {{EarPose::Neutral, EarPose::Neutral}, timing::surprised[1].moveMs, timing::surprised[1].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame questionedFrames[] = {
    {{EarPose::Tilted, EarPose::Perked}, timing::questioned[0].moveMs, timing::questioned[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Tilted}, timing::questioned[1].moveMs, timing::questioned[1].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::questioned[2].moveMs, timing::questioned[2].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame disappointedFrames[] = {
    {{EarPose::Drooped, EarPose::Drooped}, timing::disappointed[0].moveMs, timing::disappointed[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::disappointed[1].moveMs, timing::disappointed[1].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame angryFrames[] = {
    {{EarPose::Backward, EarPose::Backward}, timing::angry[0].moveMs, timing::angry[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Drooped, EarPose::Drooped}, timing::angry[1].moveMs, timing::angry[1].holdMs, EarEasing::Linear},
    {{EarPose::Backward, EarPose::Backward}, timing::angry[2].moveMs, timing::angry[2].holdMs, EarEasing::Linear},
    {{EarPose::Drooped, EarPose::Drooped}, timing::angry[3].moveMs, timing::angry[3].holdMs, EarEasing::Linear},
    tremble({EarPose::Backward, EarPose::Backward}, timing::angry[4], EarEasing::Linear, 6, 60),
    {{EarPose::Neutral, EarPose::Neutral}, timing::angry[5].moveMs, timing::angry[5].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame offerHand[] = {
    {{EarPose::Neutral, EarPose::Neutral}, timing::offerHand[0].moveMs, timing::offerHand[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, timing::offerHand[1].moveMs, timing::offerHand[1].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::offerHand[2].moveMs, timing::offerHand[2].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame dizzy[] = {
    tremble({EarPose::Perked, EarPose::Perked}, timing::dizzy[0], EarEasing::EaseInOut, 12, 100, 100),
};

constexpr EarKeyFrame dance[] = {
    {{EarPose::Perked, EarPose::Relaxed}, timing::dance[0].moveMs, timing::dance[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Perked}, timing::dance[1].moveMs, timing::dance[1].holdMs, EarEasing::EaseInOut},
    {{EarPose::Tilted, EarPose::Perked}, timing::dance[2].moveMs, timing::dance[2].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Tilted}, timing::dance[3].moveMs, timing::dance[3].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Relaxed}, timing::dance[4].moveMs, timing::dance[4].holdMs, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Perked}, timing::dance[5].moveMs, timing::dance[5].holdMs, EarEasing::EaseInOut},
    {{EarPose::Tilted, EarPose::Perked}, timing::dance[6].moveMs, timing::dance[6].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Tilted}, timing::dance[7].moveMs, timing::dance[7].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Relaxed}, timing::dance[8].moveMs, timing::dance[8].holdMs, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Perked}, timing::dance[9].moveMs, timing::dance[9].holdMs, EarEasing::EaseInOut},
    {{EarPose::Tilted, EarPose::Perked}, timing::dance[10].moveMs, timing::dance[10].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Tilted}, timing::dance[11].moveMs, timing::dance[11].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Relaxed}, timing::dance[12].moveMs, timing::dance[12].holdMs, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Perked}, timing::dance[13].moveMs, timing::dance[13].holdMs, EarEasing::EaseInOut},
    {{EarPose::Tilted, EarPose::Perked}, timing::dance[14].moveMs, timing::dance[14].holdMs, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Tilted}, timing::dance[15].moveMs, timing::dance[15].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::dance[16].moveMs, timing::dance[16].holdMs, EarEasing::EaseInOut},
};

static_assert(arraySize(offerHand) == arraySize(timing::offerHand), "Ear offerHand frame count mismatch");
static_assert(arraySize(dizzy) == arraySize(timing::dizzy), "Ear dizzy frame count mismatch");
static_assert(arraySize(dance) == arraySize(timing::dance), "Ear dance frame count mismatch");

static_assert(arraySize(idleFrames) == arraySize(timing::idle), "Ear idle frame count mismatch");
static_assert(arraySize(greetingFrames) == arraySize(timing::greeting), "Ear greeting frame count mismatch");
static_assert(arraySize(happyFrames) == arraySize(timing::happy), "Ear happy frame count mismatch");
static_assert(arraySize(surprisedFrames) == arraySize(timing::surprised), "Ear surprised frame count mismatch");
static_assert(arraySize(questionedFrames) == arraySize(timing::questioned), "Ear questioned frame count mismatch");
static_assert(arraySize(disappointedFrames) == arraySize(timing::disappointed), "Ear disappointed frame count mismatch");
static_assert(arraySize(angryFrames) == arraySize(timing::angry), "Ear angry frame count mismatch");

constexpr EarMotion idleMotion{idleFrames, arraySize(idleFrames)};

constexpr EarMotion greetingMotion{
    greetingFrames,
    arraySize(greetingFrames)
};

constexpr EarMotion happyMotion{
    happyFrames,
    arraySize(happyFrames)
};

constexpr EarMotion surprisedMotion{
    surprisedFrames,
    arraySize(surprisedFrames)
};

constexpr EarMotion questionedMotion{
    questionedFrames,
    arraySize(questionedFrames)
};

constexpr EarMotion disappointedMotion{
    disappointedFrames,
    arraySize(disappointedFrames)
};

constexpr EarMotion angryMotion{
    angryFrames,
    arraySize(angryFrames)
};

constexpr EarMotion offerHandMotion{
    offerHand,
    arraySize(offerHand)
};

constexpr EarMotion dizzyMotion{
    dizzy,
    arraySize(dizzy)
};
constexpr EarMotion danceMotion{dance, arraySize(dance)};

}

const EarMotion& getEarMotion(
    Emotion emotion
) {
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

const EarMotion& getEarActionMotion(CharacterAction action) {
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
