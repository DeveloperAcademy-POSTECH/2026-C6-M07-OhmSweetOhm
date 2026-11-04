#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace NFCProtocol {
constexpr uint8_t tagType = 0x20, feedType = 0x21, ackType = 0x22;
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
inline uint32_t sequence(const uint8_t* packet) {
    return (uint32_t(packet[2]) << 24) | (uint32_t(packet[3]) << 16) |
           (uint32_t(packet[4]) << 8) | packet[5];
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
inline std::array<uint8_t,7> ack(uint32_t seq, bool accepted) {
    std::array<uint8_t,7> packet{};
    header(packet.data(), ackType, seq); packet[6] = accepted ? 1 : 0;
    return packet;
}

/// Own on ONE integration task. BLE callbacks enqueue packets; never call concurrently.
/// A new connection clears the session. No offline replay and no automatic feed retries.
class FeedingSession {
public:
    void reset() { pending_ = completed_ = 0; waiting_ = hasCompleted_ = false; }
    bool observe(uint32_t seq) {
        if (waiting_ || (hasCompleted_ && seq == completed_)) return false;
        pending_ = seq; waiting_ = true; return true;
    }
    // play returns true only after accepting the exact emotion into the motion queue.
    template<class Play> bool feed(const uint8_t* data, size_t size, Play play, bool& accepted) {
        if (!data || size != 7 || data[0] != 1 || data[1] != feedType) return false;
        const auto seq = sequence(data);
        if (hasCompleted_ && seq == completed_) { accepted = true; return true; }
        accepted = waiting_ && seq == pending_ && data[6] <= 6 && play(data[6]);
        if (accepted) { completed_ = seq; hasCompleted_ = true; }
        if (waiting_ && seq == pending_) waiting_ = false;
        return true;
    }
    void expire() { waiting_ = false; }
private:
    uint32_t pending_ = 0, completed_ = 0;
    bool waiting_ = false, hasCompleted_ = false;
};
}
