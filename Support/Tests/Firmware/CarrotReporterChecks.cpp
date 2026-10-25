#include <cassert>
#include <string>
#include <vector>
#include <limits>
#include "OSOCarrotReporter.h"

struct Receiver {
    bool ready = true;
    std::vector<std::string> packets;
    static bool send(const uint8_t* bytes, size_t size, void* context) {
        auto& self = *static_cast<Receiver*>(context);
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
    assert(!reporter.reportUID(wrong, sizeof(wrong), 0, Receiver::send, &sink));
    assert(reporter.reportUID(uid, size, 10, Receiver::send, &sink));
    assert(sink.packets.back() == "01:C:00000001");
    assert(!reporter.reportUID(uid, size, 100, Receiver::send, &sink));
    reporter.reportUID(nullptr, 0, 499, Receiver::send, &sink);
    assert(!reporter.reportUID(uid, size, 500, Receiver::send, &sink)); // 399ms absence: still held
    reporter.reportUID(nullptr, 0, 900, Receiver::send, &sink);
    assert(reporter.reportUID(uid, size, 901, Receiver::send, &sink));
    assert(sink.packets.back() == "01:C:00000002");
    // Offline tags are not delivered later when the subscriber becomes ready.
    reporter.reportUID(nullptr, 0, 1400, Receiver::send, &sink);
    sink.ready = false;
    assert(!reporter.reportUID(uid, size, 1500, Receiver::send, &sink));
    sink.ready = true;
    assert(!reporter.reportUID(uid, size, 1600, Receiver::send, &sink));
    reporter.reportUID(nullptr, 0, 2000, Receiver::send, &sink);
    assert(reporter.reportUID(uid, size, 2001, Receiver::send, &sink));
    assert(sink.packets.back() == "01:C:00000004");
    OSOCarrotReporter wrap;
    assert(wrap.reportUID(uid, size, UINT32_MAX - 100, Receiver::send, &sink));
    wrap.reportUID(nullptr, 0, 299, Receiver::send, &sink); // 400ms across millis wrap
    assert(wrap.reportUID(uid, size, 300, Receiver::send, &sink));
    assert(!reporter.reportUID(uid, size - 1, 2002, Receiver::send, &sink));
    puts("PASS: firmware UID, held-tag release, offline suppression, exact wire payload, millis overflow");
}
