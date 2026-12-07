#include "ble/BinaryProtocolV1.h"

namespace BinaryProtocolV1 {

bool decodeSetEmotion(
    const uint8_t* data,
    size_t size,
    uint8_t& emotion
) {
    if (data == nullptr || size != setEmotionPacketSize) {
        return false;
    }

    if (data[0] != version || data[1] != setEmotionMessageType) {
        return false;
    }

    const uint8_t candidate = data[2];
    if (candidate < minimumEmotion || candidate > maximumEmotion) {
        return false;
    }

    emotion = candidate;
    return true;
}

bool decodeSetAction(
    const uint8_t* data,
    size_t size,
    uint8_t& action
) {
    if (data == nullptr || size != setActionPacketSize) {
        return false;
    }

    if (data[0] != version || data[1] != setActionMessageType) {
        return false;
    }

    const uint8_t candidate = data[2];
    if (
        candidate != offerHandAction &&
        candidate != dizzyAction &&
        candidate != nodAction &&
        candidate != danceAction &&
        candidate != walkAction &&
        candidate != walkNoArmsAction
    ) {
        return false;
    }

    action = candidate;
    return true;
}

bool decodePhoneAttachmentStateRequest(const uint8_t* data, size_t size) {
    return
        data != nullptr &&
        size == phoneAttachmentStateRequestPacketSize &&
        data[0] == version &&
        data[1] == phoneAttachmentMessageType;
}

std::array<uint8_t, phoneAttachmentStatePacketSize>
encodePhoneAttachmentState(bool attached) {
    return {
        version,
        phoneAttachmentMessageType,
        attached ? phoneAttached : phoneDetached,
    };
}

}  // namespace BinaryProtocolV1
