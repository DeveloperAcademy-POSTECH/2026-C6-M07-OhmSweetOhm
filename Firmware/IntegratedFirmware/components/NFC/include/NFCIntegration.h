#pragma once
#include "NFCProtocol.h"

/// Run on the main integration task. Queue UID reads onto that task.
/// notify(data,size) returns true only for a connected, subscribed, READY peer.
/// A tag is a one-way notification: no app reply is awaited and nothing expires.
class NFCIntegration {
public:
    void connected(bool ready) {
        if (ready_ != ready) hasSent_ = false;
        ready_ = ready;
    }
    template<class Notify>
    bool tag(uint32_t sequence, const uint8_t* uid, size_t size, Notify notify) {
        if (!ready_ || !NFCProtocol::isCarrot(uid,size)) return false;
        if (hasSent_ && sequence == lastSequence_) return false;
        const auto packet = NFCProtocol::tag(sequence,uid);
        if (!notify(packet.data(),packet.size())) return false;
        lastSequence_ = sequence; hasSent_ = true;
        return true;
    }
private:
    bool ready_ = false, hasSent_ = false;
    uint32_t lastSequence_ = 0;
};
