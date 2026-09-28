#pragma once

#include <Arduino.h>

enum class EarEmotion : uint8_t {
    Idle = 0,
    Greeting = 1,
    Happy = 2,
    Surprised = 3,
    Questioned = 4,
    Disappointed = 5,
    Angry = 6
};

inline bool isValidEmotion(uint8_t value) {
    return value <= static_cast<uint8_t>(EarEmotion::Angry);
}