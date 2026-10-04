#include "EarMotion.h"

namespace {

template <typename T, size_t N>
constexpr size_t arraySize(
    const T (&)[N]
) {
    return N;
}

constexpr EarKeyFrame greetingFrames[] = {
    {{EarPose::Relaxed, EarPose::Relaxed}, 120, 50, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, 120, 50, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Relaxed}, 120, 50, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, 120, 100, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, 180, 0, EarEasing::EaseInOut},
};

constexpr EarKeyFrame happyFrames[] = {
    {{EarPose::Perked, EarPose::Perked}, 150, 100, EarEasing::EaseInOut},
    {{EarPose::Relaxed, EarPose::Relaxed}, 150, 50, EarEasing::EaseInOut},
    {{EarPose::Perked, EarPose::Perked}, 150, 150, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, 220, 0, EarEasing::EaseInOut},
};

constexpr EarKeyFrame surprisedFrames[] = {
    {{EarPose::Perked, EarPose::Perked}, 80, 300, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, 250, 0, EarEasing::EaseInOut},
};

constexpr EarKeyFrame questionedFrames[] = {
    {{EarPose::Perked, EarPose::Drooped}, 250, 700, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, 300, 0, EarEasing::EaseInOut},
};

constexpr EarKeyFrame disappointedFrames[] = {
    {{EarPose::Perked, EarPose::Perked}, 150, 250, EarEasing::EaseInOut},
    {{EarPose::Drooped, EarPose::Drooped}, 1200, 500, EarEasing::EaseInOut},
    {{EarPose::Neutral, EarPose::Neutral}, 400, 0, EarEasing::EaseInOut},
};

constexpr EarKeyFrame angryFrames[] = {
    {{EarPose::Backward, EarPose::Backward}, 100, 100, EarEasing::EaseInOut},
    {{EarPose::Drooped, EarPose::Drooped}, 50, 0, EarEasing::Linear},
    {{EarPose::Backward, EarPose::Backward}, 50, 0, EarEasing::Linear},
    {{EarPose::Drooped, EarPose::Drooped}, 50, 0, EarEasing::Linear},
    {{EarPose::Backward, EarPose::Backward}, 50, 200, EarEasing::Linear},
    {{EarPose::Neutral, EarPose::Neutral}, 250, 0, EarEasing::EaseInOut},
};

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
    EarEmotion emotion
) {
    switch (emotion) {
        case EarEmotion::Greeting:
            return greetingMotion;

        case EarEmotion::Happy:
            return happyMotion;

        case EarEmotion::Surprised:
            return surprisedMotion;

        case EarEmotion::Questioned:
            return questionedMotion;

        case EarEmotion::Disappointed:
            return disappointedMotion;

        case EarEmotion::Angry:
            return angryMotion;

        case EarEmotion::Idle:
        default:
            // Idle은 EarController에서 별도로 처리합니다.
            return greetingMotion;
    }
}