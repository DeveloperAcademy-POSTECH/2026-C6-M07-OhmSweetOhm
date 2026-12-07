#pragma once

#include <array>
#include <atomic>
#include <cstdarg>
#include <cstdint>
#include <cstdio>

namespace tilt::diagnostics {

// One producer (app_main until task handoff, then controlTask), one consumer.
// No heap, locks, stdout or waiting on the producer path. Full/truncated lines
// are discarded as a whole so the remaining CSV records stay parseable.
class DiagnosticLog {
public:
    static constexpr std::size_t kLineBytes = 512;
    static constexpr std::uint32_t kCapacity = 64;
    struct Line { char text[kLineBytes]{}; std::size_t size = 0; };

    bool push(const char* tag, std::uint32_t seq, std::int64_t t_ms,
              const char* format, std::va_list args, bool metadata = true) {
        const auto head = head_.load(std::memory_order_relaxed);
        if (head - tail_.load(std::memory_order_acquire) == kCapacity) return drop();
        auto& line = lines_[head % kCapacity];
        const int prefix = metadata ? std::snprintf(line.text, kLineBytes, "%s,%lu,%lld%s", tag,
            static_cast<unsigned long>(seq), static_cast<long long>(t_ms), *format ? "," : "") : 0;
        if (prefix < 0 || static_cast<std::size_t>(prefix) >= kLineBytes - 1) return drop();
        const auto used = static_cast<std::size_t>(prefix);
        const int body = std::vsnprintf(line.text + used, kLineBytes - used, format, args);
        if (body < 0 || static_cast<std::size_t>(body) >= kLineBytes - used - 1) return drop();
        line.size = used + static_cast<std::size_t>(body);
        if (body == 0 && metadata && *format) --line.size;  // omit an empty payload delimiter
        line.text[line.size++] = '\n';
        head_.store(head + 1, std::memory_order_release);
        return true;
    }

    bool pop(Line& line) {
        const auto tail = tail_.load(std::memory_order_relaxed);
        if (tail == head_.load(std::memory_order_acquire)) return false;
        line = lines_[tail % kCapacity];
        tail_.store(tail + 1, std::memory_order_release);
        return true;
    }

    std::uint32_t dropped() const { return dropped_.load(std::memory_order_relaxed); }

private:
    // Only the producer changes this count; load/store avoids a CAS retry loop.
    bool drop() {
        dropped_.store(dropped_.load(std::memory_order_relaxed) + 1, std::memory_order_relaxed);
        return false;
    }
#ifndef ESP_PLATFORM
    static_assert(std::atomic<std::uint32_t>::is_always_lock_free);
#endif
    // On ESP32-S3 IDF's PSRAM atomic workaround reports !is_always_lock_free.
    // Keep the whole log in internal DRAM: IDF routes its 32-bit atomic
    // loads/stores to hardware there, rather than the external-RAM spinlock.
    std::array<Line, kCapacity> lines_{};
    std::atomic<std::uint32_t> head_{0}, tail_{0}, dropped_{0};
};

}  // namespace tilt::diagnostics
