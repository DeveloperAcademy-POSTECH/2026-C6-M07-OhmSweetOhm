#pragma once

#include <algorithm>
#include <cstdint>

namespace tilt::diagnostics {

struct ImuReadStats {
    std::uint32_t ok = 0, fail = 0, consec_fail = 0;
    std::int64_t read_us_max = 0, dt_min_us = 0, dt_max_us = 0, loop_dt_max_us = 0;
    std::int64_t previous_success_us = 0;

    void reset() { *this = {}; }
    void observe(bool attempted, bool succeeded, std::int64_t read_us, std::int64_t finished_us) {
        if (!attempted) return;
        read_us_max = std::max(read_us_max, read_us);
        if (!succeeded) { ++fail; ++consec_fail; return; }
        ++ok;
        consec_fail = 0;
        if (previous_success_us != 0) {
            const auto dt = finished_us - previous_success_us;
            if (dt_min_us == 0 || dt < dt_min_us) dt_min_us = dt;
            dt_max_us = std::max(dt_max_us, dt);
        }
        previous_success_us = finished_us;
    }
    void observeLoop(std::int64_t dt_us) { loop_dt_max_us = std::max(loop_dt_max_us, dt_us); }
};

}  // namespace tilt::diagnostics
