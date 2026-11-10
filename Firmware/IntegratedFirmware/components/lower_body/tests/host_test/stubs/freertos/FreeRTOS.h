#pragma once
#include <cstdint>
using TickType_t = std::uint32_t;
// Match the standalone test's existing 100 Hz scheduler for delay conversion.
#define pdMS_TO_TICKS(ms) ((ms) / 10)
