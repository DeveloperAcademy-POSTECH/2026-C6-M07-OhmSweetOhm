#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace NFCProtocol {
// ESP32 -> app one-way notification. The app answers with an ordinary action
// command (e.g. 01 02 0D for Dance); there is no NFC-specific reply packet.
constexpr uint8_t tagType = 0x20;
inline bool isCarrot(const uint8_t* uid, size_t size) {
    constexpr uint8_t uids[][7] = {
        {0x04,0xDD,0x95,0x82,0x49,0x24,0x90},
        {0x04,0xDC,0x93,0x82,0x49,0x24,0x90},
        {0x04,0xDC,0x98,0x82,0x49,0x24,0x90}
    };
    if (!uid || size != 7) return false;
    for (const auto& known : uids) if (std::memcmp(uid, known, 7) == 0) return true;
    return false;
}
inline void header(uint8_t* packet, uint8_t type, uint32_t seq) {
    packet[0] = 1; packet[1] = type;
    for (unsigned i = 0; i < 4; ++i) packet[2+i] = uint8_t(seq >> (24-8*i));
}
inline std::array<uint8_t,13> tag(uint32_t seq, const uint8_t* uid) {
    std::array<uint8_t,13> packet{};
    header(packet.data(), tagType, seq);
    std::memcpy(packet.data()+6, uid, 7);
    return packet;
}
}
