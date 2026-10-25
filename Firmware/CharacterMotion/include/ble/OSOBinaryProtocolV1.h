#pragma once

#include <cstddef>
#include <cstdint>

namespace OSOBinaryProtocolV1 {

constexpr uint8_t version = 0x01;
constexpr uint8_t setEmotionMessageType = 0x01;
constexpr size_t setEmotionPacketSize = 3;
constexpr uint8_t minimumEmotion = 0;
constexpr uint8_t maximumEmotion = 6;

bool decodeSetEmotion(
    const uint8_t* data,
    size_t size,
    uint8_t& emotion
);

}  // namespace OSOBinaryProtocolV1
