#pragma once

#include <stdint.h>

// 감정 번호와 겹치지 않는 동작 번호. OfferHand는 귀·팔·머리 피치가 함께 재생한다.
enum class ArmAction : uint8_t {
    OfferHand = 8
};

inline bool isValidArmAction(uint8_t value) {
    return value == static_cast<uint8_t>(ArmAction::OfferHand);
}
