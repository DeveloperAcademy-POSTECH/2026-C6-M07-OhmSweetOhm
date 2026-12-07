#pragma once

#include "diagnostics/TaggedLog.h"
#include "locomotion/LocomotionRuntime.h"
#include "locomotion/RobotModeMachine.h"

namespace tilt::locomotion {

class ConsoleModeSink {
public:
    virtual ~ConsoleModeSink() = default;
    virtual void modeRequest(ConsoleRequest request) = 0;
    virtual void walkRequest(const WalkPlan& plan) = 0;
    virtual bool uartAllowed() const = 0;
    virtual bool imuEditAllowed() const = 0;
    virtual bool experimentEditAllowed() const = 0;
    virtual void printModeStatus(diagnostics::TaggedLog&) const = 0;
};

// Single control-task client. Bytes in, log records out; no USB or stdout.
// All referenced objects must outlive this console.
class LocomotionConsole {
public:
    LocomotionConsole(LocomotionRuntime& loco, diagnostics::TaggedLog& log)
        : loco_(loco), log_(log), runtime_(loco.runtime()),
          controller_(runtime_.controller()), gait_(loco.supervisor().stepper()) {}
    void setModeSink(ConsoleModeSink* sink) { mode_sink_ = sink; }
    void handleBytes(const std::uint8_t* data, std::size_t n);
    void afterCycle(const CycleReport& report, std::int64_t now_us);
    // SPACE suppresses the whole batch AND this control cycle, as before.
    bool cycleSuppressed() const { return suppress_cycle_; }
    bool csvEnabled() const { return csv_; }
    bool imuMonitorEnabled() const { return imu_monitor_; }
    void printHelp();
    void printWalkStarted();
    void printStartup(const runtime::StartupResult& startup);
    void printStop(const char* reason, esp_err_t result);
private:
    const char* stateName(runtime::ControllerState state);
    void handleInput(std::uint8_t c);
    void printParams();
    void printExperiment();
    void editExperiment(std::uint8_t key);
    void printStatus();
    void printImuMap();
    void printMounting();
    void printImuMonitor();
    void armServos();
    void startWalking();
    bool stationaryForImuEdit();
    template <typename T> void adjust(T& value, T delta, T low, T high, const char* name);
    ConsoleModeSink* mode_sink_ = nullptr;
    LocomotionRuntime& loco_;
    diagnostics::TaggedLog& log_;
    runtime::LowerBodyRuntime& runtime_;
    runtime::LowerBodyController& controller_;
    RockingStepper& gait_;
    bool csv_ = false, imu_monitor_ = false, suppress_cycle_ = false;
    std::int64_t next_monitor_us_ = 0;
};

}  // namespace tilt::locomotion
