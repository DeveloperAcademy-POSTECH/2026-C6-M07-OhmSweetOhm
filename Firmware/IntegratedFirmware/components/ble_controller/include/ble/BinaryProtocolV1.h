#pragma once

#include <cstddef>
#include <cstdint>

namespace BinaryProtocolV1 {

constexpr uint8_t version = 0x01;
constexpr uint8_t setEmotionMessageType = 0x01;
constexpr uint8_t setActionMessageType = 0x02;
constexpr size_t setEmotionPacketSize = 3;
constexpr size_t setActionPacketSize = 3;
constexpr uint8_t minimumEmotion = 0;
constexpr uint8_t maximumEmotion = 6;
constexpr uint8_t offerHandAction = 10;
constexpr uint8_t dizzyAction = 11;

bool decodeSetEmotion(
    const uint8_t* data,
    size_t size,
    uint8_t& emotion
);

bool decodeSetAction(
    const uint8_t* data,
    size_t size,
    uint8_t& action
);

}  // namespace BinaryProtocolV1
