#include <cstdio>
#include <cstdlib>
#include "../../tests/tilt_rock/main/TimingExperiment.h"

namespace {
std::int64_t now = 1000;
std::uint32_t pending = 0;
bool active = false;
std::uint64_t alarm = 0, period = 0;
void* allocated = nullptr;
esp_timer_create_args_t callback;
int failures = 0;
#define CHECK(condition) do { if (!(condition)) { \
    std::fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); ++failures; \
} } while (false)
}
std::int64_t esp_timer_get_time() { return now; }
esp_err_t esp_timer_create(const esp_timer_create_args_t* args, esp_timer_handle_t* handle) {
    callback = *args; *handle = &active; return ESP_OK;
}
bool esp_timer_is_active(esp_timer_handle_t) { return active; }
esp_err_t esp_timer_stop(esp_timer_handle_t) { active = false; return ESP_OK; }
esp_err_t esp_timer_start_periodic_at(esp_timer_handle_t, std::uint64_t step, std::uint64_t first) {
    CHECK(first > static_cast<std::uint64_t>(now));
    active = true; period = step; alarm = first; return ESP_OK;
}
void* heap_caps_malloc(std::size_t size, unsigned) { allocated = std::malloc(size); return allocated; }
TaskHandle_t xTaskGetCurrentTaskHandle() { return &pending; }
void xTaskNotifyGive(TaskHandle_t) { ++pending; }
std::uint32_t ulTaskNotifyTake(int clear, TickType_t) {
    const auto count = pending; if (clear) pending = 0; return count;
}
int main(int argc, char** argv) {
    CHECK(argc == 2);
    TimingExperiment experiment;
    CHECK(experiment.initialize() == ESP_OK);
    CHECK(period == 10000 && experiment.storageAvailable());
    const auto first = alarm;
    now = first + 30; callback.callback(callback.arg);
    auto release = experiment.wait();
    CHECK(release.due_us == static_cast<std::int64_t>(first));
    CHECK(release.count == 1 && release.model_dt_ms == 10);
    now = first + 30010;
    callback.callback(callback.arg); callback.callback(callback.arg); callback.callback(callback.arg);
    release = experiment.wait();
    CHECK(release.due_us == static_cast<std::int64_t>(first + 30000));
    CHECK(release.count == 3 && release.model_dt_ms == 30);
    const auto generation = release.generation;
    CHECK(experiment.setPeriod(20) == ESP_OK && period == 20000);
    CHECK(experiment.generation() != generation);
    CHECK(experiment.setPeriod(5) == ESP_OK && period == 5000);
    CHECK(experiment.setPeriod(7) == ESP_ERR_INVALID_ARG);
    CHECK(experiment.capture().start(0, 1000000));
    for (int i = 0; i < 3; ++i) {
        tilt::diagnostics::TimingFrame frame;
        const auto time = 100000 + i * 5000;
        frame.due_us = time; frame.task_start_us = time + 10; frame.task_end_us = time + 4500;
        frame.model_dt_ms = 5;
        auto& c = frame.cycle;
        c.started_us = time + 20; c.imu_done_us = time + 120; c.read_done_us = time + 3200;
        c.compute_done_us = time + 3500; c.write_begin_us = time + 3600; c.finished_us = time + 4400;
        c.valid_mask = 255; c.read_attempted = c.write_attempted = true;
        c.state = tilt::runtime::ControllerState::kStepTest;
        c.read_completed_us.fill(time + 3000);
        c.held_rad.fill(0); c.command_rad.fill(tilt::DEG2RAD); c.measured_rad.fill(0);
        experiment.capture().record(frame);
    }
    experiment.capture().stop();
    experiment.setMetadata("TIMING_META,capture_id_us=1,period_us=5000,acc=0,speed=0");
    if (argc == 2) {
        CHECK(std::freopen(argv[1], "w", stdout) != nullptr);
        experiment.dump();
        std::fclose(stdout);
    }
    std::free(allocated);
    return failures == 0 ? 0 : 1;
}
