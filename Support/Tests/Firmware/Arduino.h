#pragma once

// Host-only Arduino surface for testing production motion code without motors.
#include <algorithm>
#include <cstddef>
#include <cstdint>

extern unsigned long testNow;
inline unsigned long millis() { return testNow; }
inline long random(long lower, long) { return lower; }
template <typename T> T constrain(T value, T lower, T upper) {
    return std::min(std::max(value, lower), upper);
}
struct TestSerial {
    void println(const char*) {}
    template <typename... Args> void printf(const char*, Args...) {}
};
extern TestSerial Serial;
