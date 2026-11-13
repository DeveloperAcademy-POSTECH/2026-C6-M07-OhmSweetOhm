#pragma once
#include <cstdint>

namespace tilt::locomotion {
// IntegratedFirmware policy only; sim2real retains its existing defaults.
struct ModeConfig {
    std::uint32_t power_settle_ms = 500;
    std::uint32_t period_ms = 10;
    std::uint32_t stand_timeout_ms = 6000, boot_timeout_ms = 15000, settle_ms = 1500;
    std::uint32_t busy_timeout_ms = 15000, nfc_ack_timeout_ms = 3000;
    std::uint32_t bus_ack_timeout_ms = 2000, walk_stop_timeout_ms = 10000;
    float stand_tolerance_deg = 3;
    std::uint32_t release_wait_ms = 2000, release_hold_ms = 2000;
    float emergency_tilt_deg = 60, release_level_deg = 10, release_still_dps = 3;
    std::uint32_t imu_invalid_estop_ms = 200, heartbeat_timeout_ms = 100;
    std::uint32_t io_operation_heartbeat_ms = 2000;
    std::uint32_t check_window_ms = 1000;
    // BOOT/recovery settle keeps retrying the IMU check (no emotion motion yet)
    // and releases as soon as it passes, or gives up after this long.
    std::uint32_t boot_check_timeout_ms = 8000;
    // IMU read failures tolerated inside one check window (real motion still resets it).
    std::uint32_t check_max_misses = 3;
    float imu_check_still_dps = 2, imu_check_level_deg = 5;
    float imu_check_gravity_min = .95f, imu_check_gravity_max = 1.05f;
    std::uint8_t soft_start_p = 2;
    bool ear_idle_in_walk = false;
    std::uint32_t service_stack_bytes = 8192;
    unsigned service_priority = 5;
    int service_core = 1;
    std::uint32_t walk_default_max_ms = 20000, walk_watchdog_margin_ms = 2000;
    std::uint16_t walk_max_steps = 20;
};
}  // namespace tilt::locomotion
