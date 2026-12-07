#include <cassert>
#include <cstdio>
#include <string>
#include <vector>
#include "locomotion/FakeHardware.h"
#include "locomotion/LocomotionConsole.h"
using namespace tilt::locomotion;
using namespace tilt::diagnostics;

struct ModeSink final : ConsoleModeSink {
    std::vector<ConsoleRequest> requests;
    std::vector<WalkPlan> plans;
    void modeRequest(ConsoleRequest request) override { requests.push_back(request); }
    void walkRequest(const WalkPlan& plan) override { plans.push_back(plan); }
    bool experiments_allowed = true;
    bool experimentEditAllowed() const override { return experiments_allowed; }
    bool uartAllowed() const override { return false; }
    bool imuEditAllowed() const override { return false; }
    void printModeStatus(TaggedLog&) const override {}
};

int main() {
    reset();
    LowerBodyRuntime runtime;
    LocomotionRuntime loco(runtime);
    runtime.controller().configure(LocomotionRuntime::defaultControllerConfig());
    DiagnosticLog buffer;
    TaggedLog log(buffer, esp_timer_get_time);
    LocomotionConsole console(loco, log);
    auto drain = [&] {
        std::string text; DiagnosticLog::Line line;
        while (buffer.pop(line)) text.append(line.text, line.size);
        return text;
    };
    auto input = [&](const std::string& bytes) {
        console.handleBytes(reinterpret_cast<const std::uint8_t*>(bytes.data()), bytes.size());
    };
    auto cycle = [&](std::uint32_t dt = 10) {
        clock_us += dt * 1000;
        const auto report = loco.cycle(dt);
        console.afterCycle(report, clock_us);
        return report;
    };
    console.printStartup(runtime.initialize());
    auto text = drain();
    assert(text.find("[SERVO]") == 0 && text.find("[IMU] ready\n") != std::string::npos);
    assert(text.find("IMU: i live values ON/OFF | SPACE torque off | ? help\n") != std::string::npos);
    assert(text.find("INFO,") == std::string::npos);
    input("H"); text = drain();
    assert(text.find("LHP id12: mode33=") != std::string::npos);
    if (HIP_ROLL_FIXED) {
        assert(text.find("LHR id11: ABSENT (fixed, HIP_ROLL_FIXED)\n") != std::string::npos);
        assert(text.find("RHR id21: ABSENT (fixed, HIP_ROLL_FIXED)\n") != std::string::npos);
    } else {
        assert(text.find("LHR id11: mode33=") != std::string::npos);
        assert(text.find("RHR id21: mode33=") != std::string::npos);
    }
    assert(fake.absent_accesses == 0);

    input("++++++++--ty[]uj"); drain();
    assert(loco.supervisor().stepper().params().stride_mm == 20);
    assert(loco.supervisor().stepper().params().lift_mm == 10);
    input("i"); assert(console.imuMonitorEnabled() && !console.csvEnabled()); drain();
    cycle(); text = drain(); assert(text.find("IMU roll=") == 0);
    cycle(); assert(drain().empty()); // 10 Hz, not 100 Hz
    clock_us += 100000; cycle(); assert(drain().find("IMU roll=") == 0);
    input("ci"); assert(console.imuMonitorEnabled() && !console.csvEnabled()); drain();
    input("iXX"); drain();
    assert(!loco.mappingCheckedThisBoot());
    cycle(); drain(); input("kP"); text = drain();
    assert(text.find("checked_this_boot=1\n") != std::string::npos);
    assert(text.find("namespace tilt::config {\n") != std::string::npos);
    assert(text.find("defaultImuMounting()") != std::string::npos);

    input("L"); drain(); input("oskX"); text = drain();
    assert(text.find("arm rejected: level calibration in progress\n") != std::string::npos);
    assert(text.find("stand rejected\n") != std::string::npos);
    for (int i = 0; i < 100; ++i) { cycle(); text += drain(); }
    assert(text.find("Level calibrated:") != std::string::npos);
    input("ko"); text = drain();
    assert(text.find("reg85/reg41=0/0 (volatile)\n") != std::string::npos);
    input("s"); assert(drain().empty());
    for (int i = 0; i < 200; ++i) { cycle(); text = drain(); }
    assert(text == "reached STANDING (w = walk)\n");
    const auto soft = SoftStartParams{};
    const auto& exp = loco.supervisor().experiment();
    const int default_head = WalkExperimentConfig{}.walk_head_pitch_deg;
    assert(exp.walk_head_pitch_deg == default_head);
    input("eEfFgGmnq"); text = drain();
    assert(text.find("exp: damp=ON kd=0.03 | angle=ON kp=0.50 | swing=ON g=1.0 | lean=1 | soft=") != std::string::npos);
    assert(exp.soft_start.enabled != soft.enabled);
    input("ddddddq"); text = drain();
    assert(exp.walk_head_pitch_deg == -5 && text.find(" | head=-5\n") != std::string::npos);
    input("Dq"); text = drain();
    assert(exp.walk_head_pitch_deg == -4 && text.find(" | head=-4\n") != std::string::npos);
    input("DDDDDq"); text = drain();
    assert(exp.walk_head_pitch_deg == 0 && text.find(" | head=0\n") != std::string::npos);
    input("d0q"); text = drain();
    char expected[256];
    std::snprintf(expected, sizeof(expected),
        "exp: damp=OFF kd=0.02 | angle=OFF kp=0.30 | swing=OFF g=0.5 | lean=0 | soft=%s(%u steps, push %.1fmm) | head=%d\n",
        soft.enabled ? "ON" : "OFF", unsigned(soft.zero_stride_steps), double(soft.first_push_ext_mm), default_head);
    const std::string defaults = expected;
    assert(exp.walk_head_pitch_deg == default_head && text.size() >= 2 * defaults.size());
    assert(text.substr(text.size() - 2 * defaults.size()) == defaults + defaults);
    input("cw"); text = drain();
    assert(text.find("torque off)\n" + defaults) != std::string::npos);
    assert(text.find("valid_mask,pitch_f,gyro_y_f,bal_st_deg,bal_sw_deg,lean_deg,soft_active\n") != std::string::npos);
    assert(text.find("S2R_HEADER,1,") != std::string::npos);
    input("edD0q"); text = drain();
    const std::string rejected = "exp change rejected while walking\n";
    assert(text == rejected + rejected + rejected + rejected + defaults && exp.walk_head_pitch_deg == default_head);
    auto report = cycle(); text = drain();
    assert(report.wrote && text.find("S2R,1,") == 0);
    if (HIP_ROLL_FIXED) {
        assert((report.valid_mask & 0x11) == 0x11);
        assert(report.measured.position_rad[L_HIP_ROLL] == 0.0f);
        assert(report.measured.position_rad[R_HIP_ROLL] == 0.0f);
    }
    // One failed encoder axis stays absent from the CSV mask, without stopping gait.
    fake.read[2] = ESP_ERR_TIMEOUT;
    report = cycle(); text = drain();
    assert(report.wrote && report.valid_mask == 251 && text.find("nan") != std::string::npos);
    const std::string masked = std::string(",251,0.0000,0.0000,0.0000,0.0000,0.0000,") + (soft.enabled ? "1\n" : "0\n");
    assert(text.find(masked) != std::string::npos);
    fake.read[2] = ESP_OK;
    input("xx"); text = drain();
    assert(text == "stop requested: finishing with a zero-stride step\nabort: slewing to stand\n");
    for (int i = 0; i < 100; ++i) {
        report = cycle(); text = drain();
        if (report.finished) break;
    }
    assert(report.finished && text.find("walk end (abort):") != std::string::npos);

    // SPACE anywhere wins, ignores all other bytes and suppresses one cycle.
    const auto stride = loco.supervisor().stepper().params().stride_mm;
    input("+wo s"); text = drain();
    assert(text == "STOP: operator request; torque-off ESP_OK\n");
    assert(console.cycleSuppressed() && loco.mode() == WalkMode::kIdle);
    assert(loco.supervisor().stepper().params().stride_mm == stride);
    assert(runtime.hardwareState() == HardwareState::kDisarmed);
    input(""); assert(!console.cycleSuppressed());
    input("w"); assert(drain() == "walk rejected: reach STANDING first (o, s)\n");
    input("123456789a"); assert(drain().empty() && loco.mode() == WalkMode::kIdle);
    ModeSink sink;
    console.setModeSink(&sink);
    input("0123456789w?");
    assert(sink.plans.size() == 9);
    for (std::size_t i = 0; i < sink.plans.size(); ++i) {
        const auto& plan = sink.plans[i];
        assert(plan.steps == i + 1 && plan.stride_mm == -1.0f && plan.max_ms == 0);
    }
    assert(sink.requests == std::vector<ConsoleRequest>{ConsoleRequest::kWalk});
    assert(drain().find("1-9: walk N steps") != std::string::npos);
    input("a");
    assert(sink.requests.back() == ConsoleRequest::kWalkAction);
    input("b");
    assert(sink.requests.back() == ConsoleRequest::kWalkActionNoArms);
    sink.experiments_allowed = false;
    input("fq");
    assert(drain() == rejected + defaults);
    input("a3 wx");
    assert(sink.plans.size() == 9 && sink.requests.back() == ConsoleRequest::kEStop);
    assert(sink.requests.size() == 4 && console.cycleSuppressed());
    assert(buffer.dropped() == 0 && failures == 0);
}
