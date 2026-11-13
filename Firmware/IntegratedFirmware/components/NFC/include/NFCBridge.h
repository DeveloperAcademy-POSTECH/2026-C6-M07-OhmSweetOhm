#pragma once
#include <cstdint>
#include <array>

struct i2c_master_bus_t;

namespace NFCBridge {
struct Tag { std::array<uint8_t, 7> uid; uint32_t sequence; };
int64_t nowMs();
// BLE owns the queues and protocol session; all notifications execute on its host event queue.
uint32_t generation();
void postTag(const Tag& event, uint32_t generation);
void tick();
bool pollEmotion(uint8_t& emotion);
// The application owns the bus. A null bus leaves only the expiry task active.
bool start(i2c_master_bus_t* bus);
void setSuspended(bool suspended);
bool isSuspended();
}
