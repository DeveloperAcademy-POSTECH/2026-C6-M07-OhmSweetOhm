#include "EarMotion.h"

namespace {

template <typename T, size_t N>
constexpr size_t arraySize(
    const T (&)[N]
) {
    return N;
}

constexpr EarKeyFrame greetingFrames[] = {
    // 왼쪽, 오른쪽, 이동 시간, 유지 시간
    {50, 130, 120, 50, EarEasing::EaseInOut},
    {90, 90, 120, 50, EarEasing::EaseInOut},
    {50, 130, 120, 50, EarEasing::EaseInOut},
    {90, 90, 120, 50, EarEasing::EaseInOut},
};

constexpr EarKeyFrame surprisedFrames[] = {
    {90, 90, 80, 250, EarEasing::EaseInOut},
    {60, 120, 200, 0, EarEasing::EaseInOut}
};

constexpr EarKeyFrame questionedFrames[] = {
    {90, 140, 250, 700, EarEasing::EaseInOut},
    {60, 120, 300, 0, EarEasing::EaseInOut}
};

constexpr EarKeyFrame disappointedFrames[] = {
    {90, 90, 150, 300, EarEasing::EaseInOut},
    {20, 160, 1200, 500, EarEasing::EaseInOut}
};

constexpr EarKeyFrame angryFrames[] = {
    {20, 160, 100, 100, EarEasing::EaseInOut},

    {25, 155, 50, 0, EarEasing::Linear},
    {15, 165, 50, 0, EarEasing::Linear},
    {25, 155, 50, 0, EarEasing::Linear},
    {15, 165, 50, 200, EarEasing::Linear},
};

constexpr EarMotion greetingMotion{
    greetingFrames,
    arraySize(greetingFrames)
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

const EarMotion& getEarMotion(EarEmotion emotion) {
    switch (emotion) {
        case EarEmotion::Greeting:
        case EarEmotion::Happy:
            return greetingMotion;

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
            return greetingMotion;  // Idle 은 Controller 에서 별도로 처리
    }

}