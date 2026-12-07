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
    float emergency_tilt_deg = 60;
    // Legacy recovery timing, superseded by the auto_recover settings.
    std::uint32_t release_wait_ms = 2000, release_hold_ms = 2000;
    // The walk IMU mapping check still uses these bounds.
    float release_level_deg = 10, release_still_dps = 3;
    float auto_recover_tilt_deg = 45;
    std::uint32_t auto_recover_wait_ms = 1000, auto_recover_hold_ms = 500;
    std::uint8_t auto_recover_max_failures = 3;
    std::uint32_t recovery_settle_ms = 300;
    std::uint32_t imu_invalid_estop_ms = 200, heartbeat_timeout_ms = 100;
    std::uint32_t io_operation_heartbeat_ms = 2000;
    std::uint32_t check_window_ms = 1000;
    std::uint32_t walk_level_timeout_ms = 5000;
    // IMU read failures tolerated inside one check window (real motion still resets it).
    std::uint32_t check_max_misses = 3;
    // Automatic level calibration (console 'L') before the automatic IMU check
    // ('k') after NFC pauses, on every walk request.
    // Stillness before L is judged by variation only (max-min inside the window),
    // so a stale gyro bias or mounting offset cannot block it.
    std::uint32_t level_quiet_ms = 500;
    float level_quiet_tilt_deg = 0.5f, level_quiet_rate_dps = 1.0f;
    float level_max_tilt_deg = 20;          // never level while obviously tilted/held
    std::uint32_t level_timeout_ms = 3000;  // L itself takes 100 samples (~1 s)
    std::uint32_t level_check_ms = 2500;    // after L the check must pass, else L is redone
    float imu_check_still_dps = 2, imu_check_level_deg = 5;
    // Sanity range only (tilt uses the accel direction, not its magnitude).
    // This MPU6050 reads |g| ~= 0.93-0.96 at rest (2026-11-13), so 0.95 rejected every check.
    float imu_check_gravity_min = .85f, imu_check_gravity_max = 1.15f;
    std::uint8_t soft_start_p = 2;
    bool ear_idle_in_walk = false;
    std::uint32_t service_stack_bytes = 8192;
    unsigned service_priority = 5;
    int service_core = 1;
    std::uint32_t walk_default_max_ms = 20000, walk_watchdog_margin_ms = 2000;
    std::uint16_t walk_max_steps = 100;
};
}  // namespace tilt::locomotion
