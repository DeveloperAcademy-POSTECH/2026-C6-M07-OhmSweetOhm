#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include "runtime/LowerBodyController.h"

namespace tilt::diagnostics {
// Times describe software calls, not UART wire edges or servo-side sampling.
struct ControlCycleSample {
    std::int64_t started_us = 0, imu_done_us = 0, read_done_us = 0;
    std::int64_t compute_done_us = 0, write_begin_us = 0, finished_us = 0;
    runtime::JointArray held_rad{}, command_rad{}, measured_rad{}, velocity_rad_s{};
    std::array<std::uint16_t, NUM_JOINTS> velocity_raw{};
    std::array<std::uint8_t, NUM_JOINTS> servo_status{};
    std::int64_t sync_read_started_us = 0, sync_read_finished_us = 0;
    // Per-joint receipt times are meaningful only in the sequential path.
    std::array<std::int64_t, NUM_JOINTS> read_completed_us{};
    std::uint32_t valid_mask = 0;
    std::int32_t write_error = 0, stop_error = 0;
    bool read_attempted = false, write_attempted = false;
    runtime::ControllerState state = runtime::ControllerState::kUnarmed;
    runtime::ControllerEvents events;
    std::uint32_t steps = 0;
    std::uint8_t phase = 0, swing = 0;
};
struct TimingFrame {
    ControlCycleSample cycle;
    std::int64_t due_us = 0, task_start_us = 0, task_end_us = 0;
    std::uint32_t releases = 1, model_dt_ms = 10, input_bytes = 0;
};
// Storage and scheduling belong to the caller. No allocation, output or task.
class ControlCapture {
public:
    void attach(TimingFrame* storage, std::size_t capacity) { storage_ = storage; capacity_ = capacity; }
    bool start(std::int64_t now_us, std::int64_t duration_us = 8000000) {
        if (recording_ || !storage_ || capacity_ == 0 || duration_us <= 0) return false;
        size_ = 0; full_ = false; started_us_ = now_us; duration_us_ = duration_us;
        recording_ = true; return true;
    }
    TimingFrame* record(const TimingFrame& frame) {
        if (!recording_) return nullptr;
        if (size_ == capacity_) { full_ = true; recording_ = false; return nullptr; }
        storage_[size_++] = frame;
        if (frame.task_end_us - started_us_ >= duration_us_) recording_ = false;
        return &storage_[size_ - 1];
    }
    void stop() { recording_ = false; }
    bool recording() const { return recording_; }
    bool full() const { return full_; }
    std::size_t size() const { return size_; }
    const TimingFrame& operator[](std::size_t index) const { return storage_[index]; }
private:
    TimingFrame* storage_ = nullptr;
    std::size_t capacity_ = 0, size_ = 0;
    bool recording_ = false, full_ = false;
    std::int64_t started_us_ = 0, duration_us_ = 0;
};
}  // namespace tilt::diagnostics
