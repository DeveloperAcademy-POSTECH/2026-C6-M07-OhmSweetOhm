#include "ble/OSOBinaryProtocolV1.h"

namespace OSOBinaryProtocolV1 {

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

}  // namespace OSOBinaryProtocolV1
