#include "diagnostics/TaggedLog.h"

namespace tilt::diagnostics {
void TaggedLog::logLine(Tag tag, const char* format, ...) {
    static constexpr const char* names[] = {"INFO", "HELP", "PARAMS", "STATUS", "STOP", "IMU",
                                           "S2R", "S2R_HEADER", "MAP", "MOUNT", "CAL"};
    static_assert(sizeof(names) / sizeof(*names) == static_cast<std::size_t>(Tag::kCount));
    const auto index = static_cast<std::size_t>(tag);
    if (index >= sequences_.size()) return;
    std::va_list args;
    va_start(args, format);
    buffer_.push(names[index], ++sequences_[index], (clock_() - boot_us_) / 1000,
                 format, args, tag == Tag::kS2r || tag == Tag::kS2rHeader);
    va_end(args);
}
}  // namespace tilt::diagnostics
