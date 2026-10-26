#include <cassert>
#include <string>
#include <vector>
#include <limits>
#include "OSOCarrotReporter.h"

struct Receiver {
    bool ready = true;
    int reactions = 0;
    static void react(uint8_t emotion, void* context) {
        assert(emotion == 2);
        ++static_cast<Receiver*>(context)->reactions;
    }
    std::vector<std::string> packets;
    static bool send(const uint8_t* bytes, size_t size, void* context) {
        auto& self = *static_cast<Receiver*>(context);
        assert(self.reactions > 0); // local body reaction precedes phone notification
        if (!self.ready) { return false; }
        assert(size == 13 && bytes[size] == 0);
        self.packets.emplace_back(reinterpret_cast<const char*>(bytes), size);
        return true;
    }
};
int main() {
    Receiver sink;
    OSOCarrotReporter reporter;
    const uint8_t wrong[] = {0, 1, 2, 3};
    const auto* uid = OSOCarrotConfig::CARROT_UID;
    const auto size = OSOCarrotConfig::CARROT_UID_SIZE;
    assert(!reporter.reportUID(wrong, sizeof(wrong), 0, Receiver::send, &sink, Receiver::react));
    assert(reporter.reportUID(uid, size, 10, Receiver::send, &sink, Receiver::react));
    assert(sink.packets.back() == "01:H:00000001");
    assert(!reporter.reportUID(uid, size, 100, Receiver::send, &sink, Receiver::react));
    reporter.reportUID(nullptr, 0, 499, Receiver::send, &sink, Receiver::react);
    assert(!reporter.reportUID(uid, size, 500, Receiver::send, &sink, Receiver::react)); // 399ms absence: still held
    reporter.reportUID(nullptr, 0, 900, Receiver::send, &sink, Receiver::react);
    assert(reporter.reportUID(uid, size, 901, Receiver::send, &sink, Receiver::react));
    assert(sink.packets.back() == "01:H:00000002");
    // Offline tags are not delivered later when the subscriber becomes ready.
    reporter.reportUID(nullptr, 0, 1400, Receiver::send, &sink, Receiver::react);
    sink.ready = false;
    assert(!reporter.reportUID(uid, size, 1500, Receiver::send, &sink, Receiver::react));
    const int offlineReactions = sink.reactions;
    assert(offlineReactions == 3); // offline NFC still moves the body
    sink.ready = true;
    assert(!reporter.reportUID(uid, size, 1600, Receiver::send, &sink, Receiver::react));
    reporter.reportUID(nullptr, 0, 2000, Receiver::send, &sink, Receiver::react);
    assert(reporter.reportUID(uid, size, 2001, Receiver::send, &sink, Receiver::react));
    assert(sink.packets.back() == "01:H:00000004");
    assert(sink.reactions == 4);
    OSOCarrotReporter wrap;
    assert(wrap.reportUID(uid, size, UINT32_MAX - 100, Receiver::send, &sink, Receiver::react));
    wrap.reportUID(nullptr, 0, 299, Receiver::send, &sink, Receiver::react); // 400ms across millis wrap
    assert(wrap.reportUID(uid, size, 300, Receiver::send, &sink, Receiver::react));
    assert(!reporter.reportUID(uid, size - 1, 2002, Receiver::send, &sink, Receiver::react));
    puts("PASS: firmware UID, held-tag release, offline suppression, exact wire payload, millis overflow");
}
