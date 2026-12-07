#pragma once

#include <array>
#include <cstddef>
#include <cstdint>

namespace BinaryProtocolV1 {

constexpr uint8_t version = 0x01;
constexpr uint8_t setEmotionMessageType = 0x01;
constexpr uint8_t setActionMessageType = 0x02;
constexpr uint8_t phoneAttachmentMessageType = 0x03;
constexpr size_t setEmotionPacketSize = 3;
constexpr size_t setActionPacketSize = 3;
constexpr size_t phoneAttachmentStateRequestPacketSize = 2;
constexpr size_t phoneAttachmentStatePacketSize = 3;
constexpr uint8_t minimumEmotion = 0;
constexpr uint8_t maximumEmotion = 6;
constexpr uint8_t offerHandAction = 10;
constexpr uint8_t dizzyAction = 11;
constexpr uint8_t nodAction = 12;
constexpr uint8_t danceAction = 13;
constexpr uint8_t walkAction = 14;
constexpr uint8_t walkNoArmsAction = 15;
constexpr uint8_t phoneDetached = 0x00;
constexpr uint8_t phoneAttached = 0x01;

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

bool decodePhoneAttachmentStateRequest(const uint8_t* data, size_t size);

std::array<uint8_t, phoneAttachmentStatePacketSize>
encodePhoneAttachmentState(bool attached);

}  // namespace BinaryProtocolV1
