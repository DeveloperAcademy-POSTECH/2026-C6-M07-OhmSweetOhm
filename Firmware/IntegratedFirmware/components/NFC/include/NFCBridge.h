#pragma once
#include <cstdint>
#include <array>

struct i2c_master_bus_t;

namespace NFCBridge {
struct Tag { std::array<uint8_t, 7> uid; uint32_t sequence; };
int64_t nowMs();
// BLE owns the tag queue; all notifications execute on its host event queue.
uint32_t generation();
void postTag(const Tag& event, uint32_t generation);
void tick();
// The application owns the bus. A null bus leaves only the BLE tick task active.
bool start(i2c_master_bus_t* bus);
void setSuspended(bool suspended);
bool isSuspended();
}
