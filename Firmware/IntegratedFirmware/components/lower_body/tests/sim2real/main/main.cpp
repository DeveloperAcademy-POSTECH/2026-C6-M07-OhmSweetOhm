// Device setup and scheduling only. All gait, safety and console logic lives in lower_body.
#include <algorithm>
#include <cstdio>
#include "config/ImuMountingConfig.h"
#include "diagnostics/TaggedLog.h"
#include "locomotion/LocomotionConsole.h"
#include "driver/usb_serial_jtag.h"
#include "driver/usb_serial_jtag_vfs.h"
#include "esp_attr.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
DRAM_ATTR tilt::diagnostics::DiagnosticLog s_log;
tilt::diagnostics::TaggedLog s_tagged(s_log, esp_timer_get_time);
tilt::runtime::LowerBodyRuntime s_runtime(tilt::config::defaultImuMounting());
tilt::locomotion::LocomotionRuntime s_loco(s_runtime);
tilt::locomotion::LocomotionConsole s_console(s_loco, s_tagged);

void logTask(void*) {
    tilt::diagnostics::DiagnosticLog::Line line;
    std::uint32_t reported_drops = 0;
    while (true) {
        if (!s_log.pop(line)) { vTaskDelay(1); continue; }
        const auto drops = s_log.dropped();
        if (drops != reported_drops) {
            char notice[96];
            const int n = std::snprintf(notice, sizeof(notice), "Log warning: %lu lines dropped\n", static_cast<unsigned long>(drops));
            std::fwrite(notice, 1, static_cast<std::size_t>(n), stdout);
            reported_drops = drops;
        }
        std::fwrite(line.text, 1, line.size, stdout);
    }
}

void controlTask(void*) {
    TickType_t last_wake = xTaskGetTickCount();
    const TickType_t period = std::max<TickType_t>(1, pdMS_TO_TICKS(tilt::CONTROL_PERIOD_MS));
    auto last_cycle_us = esp_timer_get_time();
    while (true) {
        vTaskDelayUntil(&last_wake, period);
        const auto now = esp_timer_get_time();
        const auto dt_us = now - last_cycle_us;
        s_loco.observeLoop(dt_us);
        last_cycle_us = now;
        std::uint8_t inputs[32]{}, ch = 0;
        std::size_t n = 0;
        while (n < sizeof(inputs) && usb_serial_jtag_read_bytes(&ch, 1, 0) > 0) inputs[n++] = ch;
        s_console.handleBytes(inputs, n);
        if (s_console.cycleSuppressed()) continue;
        const auto report = s_loco.cycle(static_cast<std::uint32_t>(dt_us / 1000));
        s_console.afterCycle(report, now);
    }
}
}  // namespace

extern "C" void app_main() {
    s_tagged.setBootTime(esp_timer_get_time());
    s_runtime.controller().configure(tilt::locomotion::LocomotionRuntime::defaultControllerConfig());
    usb_serial_jtag_driver_config_t console = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT();
    console.tx_buffer_size = 4096;
    console.rx_buffer_size = 256;
    const esp_err_t cr = usb_serial_jtag_driver_install(&console);
    if (cr != ESP_OK) { std::printf("USB console init failed: %s\n", esp_err_to_name(cr)); return; }
    usb_serial_jtag_vfs_use_driver();
    std::setvbuf(stdout, nullptr, _IONBF, 0);
    if (xTaskCreate(logTask, "sim2real_log", 4096, nullptr, 1, nullptr) != pdPASS) {
        std::printf("log task creation failed\n"); return;
    }
    const auto startup = s_runtime.initialize();
    s_console.printStartup(startup);
    if (startup.error != ESP_OK) return;
    if (xTaskCreate(controlTask, "sim2real", 8192, nullptr, 5, nullptr) != pdPASS) {
        const auto stop = s_loco.eStop("task creation failed");
        s_console.printStop(stop.reason, stop.torque_off);
    }
}
