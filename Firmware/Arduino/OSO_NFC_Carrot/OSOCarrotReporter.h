#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#include "OSOCarrotConfig.h"

// Reader/BLE-independent integration unit. Call only from the main loop/task.
// The callback must return false unless the iPhone is connected, subscribed and READY.
// No offline replay: an unconnected tag must be removed and presented again.
class OSOCarrotReporter {
public:
    using React = void (*)(uint8_t, void*);
    using Notify = bool (*)(const uint8_t*, size_t, void*);

    bool reportUID(const uint8_t* uid, size_t size, uint32_t now, Notify send, void* context, React react = nullptr) {
        const bool carrot = uid != nullptr && size == OSOCarrotConfig::CARROT_UID_SIZE
            && memcmp(uid, OSOCarrotConfig::CARROT_UID, size) == 0;
        if (carrot) {
            lastSeen_ = now;
            if (!held_) {
                held_ = true;
                return sendTestCarrot(send, context, react);
            }
        } else if (held_ && uint32_t(now - lastSeen_) >= OSOCarrotConfig::TAG_RELEASE_MS) {
            held_ = false;
        }
        return false;
    }

    bool sendTestCarrot(Notify send, void* context, React react = nullptr) {
        // Body happiness starts locally, even without a connected iPhone.
        if (react != nullptr) { react(2, context); }
        char packet[14]; // 13 wire bytes + local NUL terminator; do NOT transmit the NUL.
        snprintf(packet, sizeof(packet), "01:H:%08lX", static_cast<unsigned long>(++sequence_));
        return send != nullptr && send(reinterpret_cast<const uint8_t*>(packet), 13, context);
    }

private:
    uint32_t sequence_ = 0;
    uint32_t lastSeen_ = 0;
    bool held_ = false;
};
