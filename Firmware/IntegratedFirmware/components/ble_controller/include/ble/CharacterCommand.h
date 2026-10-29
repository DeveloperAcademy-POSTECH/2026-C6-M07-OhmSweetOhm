#pragma once

#include <cstdint>

enum class CharacterCommandType : uint8_t {
    Emotion,
    Action
};

struct CharacterCommand {
    CharacterCommandType type;
    uint8_t value;
};
