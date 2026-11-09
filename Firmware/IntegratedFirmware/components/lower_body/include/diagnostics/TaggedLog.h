#pragma once

#include "diagnostics/DiagnosticLog.h"

namespace tilt::diagnostics {

enum class Tag { kInfo, kHelp, kParams, kStatus, kStop, kImu, kS2r,
                 kS2rHeader, kMap, kMount, kCal, kCount };

// Single producer; the caller supplies the clock and boot epoch. No device I/O.
// The borrowed ring buffer must be in internal DRAM on ESP32-S3.
class TaggedLog {
public:
    using Clock = std::int64_t (*)();
    TaggedLog(DiagnosticLog& buffer, Clock clock, std::int64_t boot_us = 0)
        : buffer_(buffer), clock_(clock), boot_us_(boot_us) {}
    void setBootTime(std::int64_t boot_us) { boot_us_ = boot_us; }
    void logLine(Tag tag, const char* format, ...) __attribute__((format(printf, 3, 4)));
private:
    DiagnosticLog& buffer_;
    Clock clock_;
    std::int64_t boot_us_;
    std::array<std::uint32_t, static_cast<std::size_t>(Tag::kCount)> sequences_{};
};

}  // namespace tilt::diagnostics
