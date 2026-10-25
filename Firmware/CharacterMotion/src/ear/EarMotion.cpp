#include "ear/EarMotion.h"
#include "core/CharacterMotionTiming.h"

namespace {

template <typename T, size_t N>
constexpr size_t arraySize(
    const T (&)[N]
) {
    return N;
}

namespace timing = CharacterMotionTiming;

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
    {{EarPose::Perked, EarPose::Perked}, timing::surprised[0].moveMs, timing::surprised[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::surprised[1].moveMs, timing::surprised[1].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame questionedFrames[] = {
    {{EarPose::Tilted, EarPose::Perked}, timing::questioned[0].moveMs, timing::questioned[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::questioned[1].moveMs, timing::questioned[1].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame disappointedFrames[] = {
    {{EarPose::Drooped, EarPose::Drooped}, timing::disappointed[0].moveMs, timing::disappointed[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, timing::disappointed[1].moveMs, timing::disappointed[1].holdMs, EarEasing::EaseInOut},
};

constexpr EarKeyFrame angryFrames[] = {
    {{EarPose::Backward, EarPose::Backward}, timing::earAngry[0].moveMs, timing::earAngry[0].holdMs, EarEasing::EaseInOut},
    {{EarPose::Drooped, EarPose::Drooped}, timing::earAngry[1].moveMs, timing::earAngry[1].holdMs, EarEasing::Linear},
    {{EarPose::Backward, EarPose::Backward}, timing::earAngry[2].moveMs, timing::earAngry[2].holdMs, EarEasing::Linear},
    {{EarPose::Drooped, EarPose::Drooped}, timing::earAngry[3].moveMs, timing::earAngry[3].holdMs, EarEasing::Linear},
    {{EarPose::Backward, EarPose::Backward}, timing::earAngry[4].moveMs, timing::earAngry[4].holdMs, EarEasing::Linear},
    {{EarPose::Neutral, EarPose::Neutral}, timing::earAngry[5].moveMs, timing::earAngry[5].holdMs, EarEasing::EaseInOut},
};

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
