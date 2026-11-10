#pragma once
#include <cstdint>
#include <array>

namespace NFCBridge {
struct Tag { std::array<uint8_t, 7> uid; uint32_t sequence; };
int64_t nowMs();
// BLE owns the queues and protocol session; all notifications execute on its host event queue.
uint32_t generation();
void postTag(const Tag& event, uint32_t generation);
void tick();
bool pollEmotion(uint8_t& emotion);
// Starts a dedicated PN532 task. Default wiring: shared port 0, SDA 8 / SCL 10.
bool start();
void setSuspended(bool suspended);
bool isSuspended();
}
