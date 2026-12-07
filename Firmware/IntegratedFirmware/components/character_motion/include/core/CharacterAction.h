#pragma once

#include <stdint.h>

// 0~9는 감정 번호, 10 이상은 캐릭터 행동 번호로 사용한다.
enum class CharacterAction : uint8_t {
    OfferHand = 10,
    Dizzy = 11,
    Nod = 12,
    Dance = 13
};

inline bool isValidCharacterAction(uint8_t value) {
    return value == static_cast<uint8_t>(CharacterAction::OfferHand) ||
        value == static_cast<uint8_t>(CharacterAction::Dizzy) ||
        value == static_cast<uint8_t>(CharacterAction::Nod) ||
        value == static_cast<uint8_t>(CharacterAction::Dance);
}
