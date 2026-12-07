#include <cassert>
#include "diagnostics/ImuReadStats.h"

int main() {
    tilt::diagnostics::ImuReadStats stats;
    stats.observe(false, false, 999, 1000);
    assert(stats.fail == 0 && stats.read_us_max == 0);
    stats.observe(true, true, 25, 1000);
    stats.observe(true, false, 40, 5000);
    stats.observe(true, false, 35, 10000);
    assert(stats.ok == 1 && stats.fail == 2 && stats.consec_fail == 2 && stats.previous_success_us == 1000);
    stats.observe(true, true, 30, 31000);
    assert(stats.ok == 2 && stats.consec_fail == 0 && stats.dt_min_us == 30000 && stats.dt_max_us == 30000);
    stats.observe(true, true, 20, 41000);
    assert(stats.dt_min_us == 10000 && stats.dt_max_us == 30000 && stats.read_us_max == 40);
    stats.observeLoop(10000); stats.observeLoop(18000); stats.observeLoop(12000);
    assert(stats.loop_dt_max_us == 18000);
    stats.reset();
    assert(stats.ok == 0 && stats.fail == 0 && stats.consec_fail == 0 && stats.dt_min_us == 0 && stats.dt_max_us == 0);
    assert(stats.previous_success_us == 0 && stats.loop_dt_max_us == 0 && stats.read_us_max == 0);
}
