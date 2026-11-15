#include <array>
#include <cassert>
#include <cstdio>

#include "ble/BinaryProtocolV1.h"
#include "ble/CharacterCommand.h"
#include "core/CharacterAction.h"

int main() {
    const std::array<uint8_t, 3> emotion = {0x01, 0x01, 0x06};
    const std::array<uint8_t, 3> offerHand = {0x01, 0x02, 0x0A};
    const std::array<uint8_t, 3> dizzy = {0x01, 0x02, 0x0B};
    const std::array<uint8_t, 3> nod = {0x01, 0x02, 0x0C};
    const std::array<uint8_t, 3> dance = {0x01, 0x02, 0x0D};
    const std::array<uint8_t, 3> walk = {0x01, 0x02, 0x0E};
    const std::array<uint8_t, 3> walkNoArms = {0x01, 0x02, 0x0F};
    const std::array<uint8_t, 3> unknownAction = {0x01, 0x02, 0x10};
    const std::array<uint8_t, 2> attachmentRequest = {0x01, 0x03};

    uint8_t value = 0;
    assert(BinaryProtocolV1::decodeSetEmotion(emotion.data(), emotion.size(), value));
    assert(value == 6);
    assert(!BinaryProtocolV1::decodeSetAction(emotion.data(), emotion.size(), value));

    assert(BinaryProtocolV1::decodeSetAction(offerHand.data(), offerHand.size(), value));
    assert(value == 10);
    assert(!BinaryProtocolV1::decodeSetEmotion(offerHand.data(), offerHand.size(), value));

    assert(BinaryProtocolV1::decodeSetAction(dizzy.data(), dizzy.size(), value));
    assert(value == 11);
    assert(!BinaryProtocolV1::decodeSetEmotion(dizzy.data(), dizzy.size(), value));

    assert(BinaryProtocolV1::decodeSetAction(nod.data(), nod.size(), value));
    assert(value == 12);
    assert(!BinaryProtocolV1::decodeSetEmotion(nod.data(), nod.size(), value));

    assert(BinaryProtocolV1::decodeSetAction(dance.data(), dance.size(), value));
    assert(value == BinaryProtocolV1::danceAction);
    assert(!BinaryProtocolV1::decodeSetEmotion(dance.data(), dance.size(), value));

    assert(BinaryProtocolV1::decodeSetAction(walk.data(), walk.size(), value));
    assert(value == BinaryProtocolV1::walkAction);
    assert(!BinaryProtocolV1::decodeSetEmotion(walk.data(), walk.size(), value));

    assert(BinaryProtocolV1::decodeSetAction(walkNoArms.data(), walkNoArms.size(), value));
    assert(value == BinaryProtocolV1::walkNoArmsAction);
    assert(!isValidCharacterAction(value));

    assert(!BinaryProtocolV1::decodeSetAction(unknownAction.data(), unknownAction.size(), value));

    assert(BinaryProtocolV1::decodePhoneAttachmentStateRequest(
        attachmentRequest.data(), attachmentRequest.size()
    ));
    assert(!BinaryProtocolV1::decodePhoneAttachmentStateRequest(
        offerHand.data(), offerHand.size()
    ));
    assert(BinaryProtocolV1::encodePhoneAttachmentState(false) ==
        (std::array<uint8_t, 3>{0x01, 0x03, 0x00}));
    assert(BinaryProtocolV1::encodePhoneAttachmentState(true) ==
        (std::array<uint8_t, 3>{0x01, 0x03, 0x01}));

    const CharacterCommand emotionCommand{CharacterCommandType::Emotion, 1};
    const CharacterCommand actionCommand{CharacterCommandType::Action, 10};
    assert(emotionCommand.type != actionCommand.type);

    std::puts("PASS: firmware Emotion/CharacterAction 10~15/PhoneAttachment protocol separation");
}
