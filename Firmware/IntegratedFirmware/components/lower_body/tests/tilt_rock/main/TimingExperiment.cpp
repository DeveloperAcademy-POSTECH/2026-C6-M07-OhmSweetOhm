#include "TimingExperiment.h"
#include <algorithm>
#include <cstdio>
#include <new>
#include "esp_heap_caps.h"

void TimingExperiment::onTimer(void* self) {
    xTaskNotifyGive(static_cast<TimingExperiment*>(self)->task_);
}
esp_err_t TimingExperiment::initialize() {
    if (timer_ != nullptr) return ESP_ERR_INVALID_STATE;
    using tilt::diagnostics::TimingFrame;
    auto* storage = static_cast<TimingFrame*>(heap_caps_malloc(
        sizeof(TimingFrame) * kCapacity, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT));
    if (storage) {
        for (std::size_t i = 0; i < kCapacity; ++i) new (storage + i) TimingFrame{};
        capture_.attach(storage, kCapacity);
        storage_available_ = true;
    }
    task_ = xTaskGetCurrentTaskHandle();
    esp_timer_create_args_t args{};
    args.callback = onTimer; args.arg = this; args.name = "tilt_measure";
    auto result = esp_timer_create(&args, &timer_);
    if (result != ESP_OK) return result;
    return setPeriod(period_ms_);
}
esp_err_t TimingExperiment::setPeriod(std::uint32_t ms) {
    if (ms != 5 && ms != 10 && ms != 20) return ESP_ERR_INVALID_ARG;
    if (capture_.recording()) return ESP_ERR_INVALID_STATE;
    if (timer_ == nullptr) return ESP_ERR_INVALID_STATE;
    if (esp_timer_is_active(timer_)) {
        const auto stopped = esp_timer_stop(timer_);
        if (stopped != ESP_OK) return stopped;
    }
    ulTaskNotifyTake(pdTRUE, 0);
    release_index_ = 0;
    period_ms_ = ms;
    ++generation_;
    const std::int64_t period_us = ms * 1000;
    const auto first_alarm = esp_timer_get_time() + std::max<std::int64_t>(period_us, 20000);
    epoch_us_ = first_alarm - period_us;
    return esp_timer_start_periodic_at(timer_, period_us, first_alarm);
}
TimingExperiment::Release TimingExperiment::wait() {
    Release release;
    release.count = ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
    release.started_us = esp_timer_get_time();
    release_index_ += release.count;
    release.due_us = epoch_us_ + static_cast<std::int64_t>(release_index_) * (period_ms_ * 1000);
    release.model_dt_ms = static_cast<std::uint32_t>(std::min<std::uint64_t>(
        std::uint64_t(release.count) * period_ms_, 1000));
    release.generation = generation_;
    return release;
}
void TimingExperiment::setMetadata(const char* metadata) {
    std::snprintf(metadata_, sizeof(metadata_), "%s", metadata);
}
void TimingExperiment::dump() const {
    std::printf("%s\nTIMING_INFO,count=%u,capacity=%u,full=%d\n", metadata_,
                unsigned(capture_.size()), unsigned(kCapacity), capture_.full());
    std::printf("TIMING,due_us,task_start_us,task_end_us,start_us,imu_done_us,read_done_us,compute_done_us,write_begin_us,end_us,"
                "releases,model_dt_ms,input_bytes,state,valid_mask,read_attempted,write_attempted,write_error,stop_error,fault,phase,swing,steps");
    for (const auto* prefix : {"held", "cmd", "meas", "read_at"})
        for (int j = 0; j < tilt::NUM_JOINTS; ++j) std::printf(",%s_%s", prefix, tilt::JOINT_NAME[j]);
    std::printf(",sync_read_start_us,sync_read_end_us");
    for (const auto* prefix : {"servo_status", "velocity_raw", "velocity_rad_s"})
        for (int j = 0; j < tilt::NUM_JOINTS; ++j) std::printf(",%s_%s", prefix, tilt::JOINT_NAME[j]);
    std::printf("\n");
    for (std::size_t i = 0; i < capture_.size(); ++i) {
        const auto& f = capture_[i]; const auto& c = f.cycle;
        std::printf("TIMING,%lld,%lld,%lld,%lld,%lld,%lld,%lld,%lld,%lld,%lu,%lu,%lu,%d,%lu,%d,%d,%ld,%ld,%d,%u,%u,%lu",
            (long long)f.due_us, (long long)f.task_start_us, (long long)f.task_end_us, (long long)c.started_us,
            (long long)c.imu_done_us, (long long)c.read_done_us, (long long)c.compute_done_us,
            (long long)c.write_begin_us, (long long)c.finished_us, (unsigned long)f.releases, (unsigned long)f.model_dt_ms,
            (unsigned long)f.input_bytes, int(c.state), (unsigned long)c.valid_mask, c.read_attempted, c.write_attempted,
            (long)c.write_error, (long)c.stop_error, int(c.events.fault),
            unsigned(c.phase), unsigned(c.swing), (unsigned long)c.steps);
        for (const auto* values : {&c.held_rad, &c.command_rad, &c.measured_rad})
            for (float value : *values) std::printf(",%.4f", double(value * 57.2957795f));
        for (auto time : c.read_completed_us) std::printf(",%lld", (long long)time);
        std::printf(",%lld,%lld", (long long)c.sync_read_started_us, (long long)c.sync_read_finished_us);
        for (auto value : c.servo_status) std::printf(",%u", unsigned(value));
        for (auto value : c.velocity_raw) std::printf(",%u", unsigned(value));
        for (auto value : c.velocity_rad_s) std::printf(",%.6f", double(value));
        std::printf("\n");
    }
    std::printf("TIMING_END,count=%u\n", unsigned(capture_.size()));
}
