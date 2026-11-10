#pragma once
#include <array>
#include "driver/i2c_master.h"
class NFCReader {
public:
    struct Event { std::array<unsigned char,7> uid{}; unsigned sequence=1; };
    bool begin(i2c_master_bus_handle_t);
    bool isInitialized() const { return true; }
    void update();
    bool poll(Event&) { return true; }
};
