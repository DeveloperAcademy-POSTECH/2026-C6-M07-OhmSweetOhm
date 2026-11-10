#pragma once

#include "diagnostics/ControlMeasurement.h"
#include "esp_err.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

// Standalone tilt_rock experiment adapter, not a firmware-wide scheduler.
// The production lower_body component provides step(); this test supplies releases.
class TimingExperiment {
public:
    struct Release {
        std::int64_t due_us = 0, started_us = 0;
        std::uint32_t count = 1, model_dt_ms = 10, generation = 0;
    };
    esp_err_t initialize();
    esp_err_t setPeriod(std::uint32_t ms);
    Release wait();
    std::uint32_t periodMs() const { return period_ms_; }
    std::uint32_t generation() const { return generation_; }
    bool storageAvailable() const { return storage_available_; }
    tilt::diagnostics::ControlCapture& capture() { return capture_; }
    void setMetadata(const char* metadata);
    // Caller must ensure capture is stopped and actuator torque has been disabled.
    void dump() const;
private:
    static void onTimer(void* self);
    static constexpr std::size_t kCapacity = 2048;
    TaskHandle_t task_ = nullptr;
    esp_timer_handle_t timer_ = nullptr;
    std::uint32_t period_ms_ = 10, generation_ = 0;
    std::uint64_t release_index_ = 0;
    std::int64_t epoch_us_ = 0;
    bool storage_available_ = false;
    char metadata_[2048]{};
    tilt::diagnostics::ControlCapture capture_;
};
