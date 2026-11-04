#pragma once
#include "NFCProtocol.h"

/// Run on the main integration task. Queue UID reads and BLE writes onto that task.
/// notify(data,size) returns true only for a connected, subscribed, READY peer.
class NFCIntegration {
public:
    void connected(bool ready) {
        if (ready_ != ready) { session_.reset(); deadline_ = 0; }
        ready_ = ready;
    }
    template<class Notify>
    bool tag(uint32_t sequence, const uint8_t* uid, size_t size, int64_t nowMs, Notify notify) {
        if (!ready_ || !NFCProtocol::isCarrot(uid,size) || !session_.observe(sequence)) return false;
        const auto packet = NFCProtocol::tag(sequence,uid);
        if (!notify(packet.data(),packet.size())) { session_.expire(); return false; }
        sequence_ = sequence; deadline_ = nowMs+5000; return true;
    }
    template<class Play, class Notify>
    bool command(const uint8_t* data, size_t size, Play play, Notify notify) {
        if (!ready_) return false;
        bool accepted = false;
        if (!session_.feed(data,size,play,accepted)) return false;
        const auto packet = NFCProtocol::ack(NFCProtocol::sequence(data),accepted);
        notify(packet.data(),packet.size());
        if (NFCProtocol::sequence(data) == sequence_) deadline_ = 0;
        return true;
    }
    template<class Notify>
    void update(int64_t nowMs, Notify notify) {
        if (!ready_ || deadline_ == 0 || nowMs < deadline_) return;
        session_.expire(); deadline_ = 0;
        const auto packet = NFCProtocol::ack(sequence_,false);
        notify(packet.data(),packet.size());
    }
private:
    NFCProtocol::FeedingSession session_;
    bool ready_ = false;
    uint32_t sequence_ = 0;
    int64_t deadline_ = 0;
};
