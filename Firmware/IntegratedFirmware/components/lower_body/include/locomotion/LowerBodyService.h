#pragma once
#include <atomic>
#include "locomotion/LocomotionConsole.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/task.h"

namespace tilt::locomotion {
struct WalkSnapshot {
    bool active = false;
    Phase phase = Phase::kIdle;
    Leg stance = Leg::kLeft;
    std::uint16_t steps = 0;
    bool stopping = false;
    std::uint64_t sample_ms = 0;
    std::int8_t head_pitch_deg = 0;
};

// Main owns mode policy; this is the only lower_body class creating a task.
// No USB dependency: readBytes must be nonblocking (nullptr disables input).
class LowerBodyService final : public ConsoleModeSink {
public:
    using ReadBytes = int (*)(std::uint8_t*, std::size_t);
    LowerBodyService(runtime::LowerBodyRuntime& runtime, diagnostics::TaggedLog& log,
                     const ModeConfig& config = {}, ReadBytes read = nullptr);
    runtime::StartupResult initialize(i2c_master_bus_t* sensor_bus); // BOOT only, before task creation / NFC.
    bool start();
    bool send(const ServiceRequest&);
    bool poll(ServiceEvent&);
    ImuSummary imu() const;
    WalkSnapshot walk() const;
    std::uint32_t heartbeat() const { return heartbeat_.load(); }
    void beatMain() { main_heartbeat_.fetch_add(1); }
    bool context(RobotMode, ModeStage, BusOwner, StopCause, bool stationary);
private:
    struct Message {
        ServiceRequest request;
        RobotMode mode = RobotMode::kBoot;
        ModeStage stage = ModeStage::kBootStand;
        BusOwner owner = BusOwner::kService;
        StopCause cause = StopCause::kNone;
        bool stationary = false;
    };
    enum class Work { kPassive, kStanding, kWalking, kFinishing, kHolding };
    static void entry(void* arg) { static_cast<LowerBodyService*>(arg)->run(); }
    void run();
    void handle(const Message&);
    void emit(ServiceEvent);
    void fault(StopCause);
    bool beginStand(bool recovery);
    bool poseMatches();
    bool checkPose();
    bool verifyProfile();
    void snapshot();
    void snapshotWalk();
    void modeRequest(ConsoleRequest) override;
    void walkRequest(const WalkPlan&) override;
    bool uartAllowed() const override { return owns_ && work_ == Work::kWalking; }
    bool imuEditAllowed() const override;
    bool experimentEditAllowed() const override {
        return context_.mode == RobotMode::kEmotion && work_ == Work::kPassive;
    }
    void printModeStatus(diagnostics::TaggedLog&) const override;
    runtime::LowerBodyRuntime& runtime_;
    diagnostics::TaggedLog& log_;
    ModeConfig config_;
    LocomotionRuntime loco_;
    LocomotionConsole console_;
    ReadBytes read_;
    QueueHandle_t requests_ = nullptr, events_ = nullptr;
    TaskHandle_t task_ = nullptr;
    runtime::StartupResult startup_;
    std::atomic<std::uint32_t> heartbeat_{0}, main_heartbeat_{0};
    mutable portMUX_TYPE imu_mux_ = portMUX_INITIALIZER_UNLOCKED;
    ImuSummary summary_{};
    mutable portMUX_TYPE walk_mux_ = portMUX_INITIALIZER_UNLOCKED;
    WalkSnapshot walk_summary_{};
    Message context_{}; // service task only
    Message sent_context_{}; // main task only
    bool context_sent_ = false;
    bool owns_ = true, blocked_ = false, recovery_ = false, pending_fault_ = false, reset_clock_ = false;
    Work work_ = Work::kPassive;
    StopCause fault_cause_ = StopCause::kNone;
    std::uint32_t operation_token_ = 0, level_token_ = 0;
    bool level_request_ = false;
    std::uint64_t stand_started_ = 0, main_seen_at_ = 0, walk_stop_at_ = 0;
    std::uint32_t main_seen_ = 0, imu_failures_ = 0;
};
}  // namespace tilt::locomotion
