#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include "locomotion/ModeConfig.h"
#include "locomotion/WalkSupervisor.h"

namespace tilt::locomotion {
enum class RobotMode { kBoot, kEmotion, kWalk, kTransition, kEStop };
enum class BusOwner { kNone, kService, kEmotion };
enum class StopCause { kNone, kTilt, kConsole, kServo, kImu, kHeartbeat, kBoot, kProtocol };
enum class WalkArmStyle { kSwing, kHug, kNeutral };
enum class ModeStage { kBootStand, kBootSettle, kBootRelease, kStable, kBusy, kNfc,
    kWalkLevel, kWalkCheck, kPose, kStart, kWalkRelease, kCancelRelease, kStopRelease, kSyncStop,
    kRecovery, kRecoverySettle, kRecoveryRelease };
enum class ServiceOp { kRelease, kCheckPose, kWalk, kStop, kRecover, kConfirmMapping, kContext, kStopWalk, kCalibrate, kCancelCalibration };
enum class ConsoleRequest { kWalk, kStop, kRecover, kEStop, kStopWalk, kWalkAction, kWalkActionNoArms };
struct ServiceRequest {
    ServiceOp op{};
    std::uint32_t token = 0, imu_failures = 0;
    WalkPlan plan{};
};
enum class ServiceEventType { kBootDone, kReleased, kPoseChecked, kWalkStarted,
    kWalkFinished, kEStop, kRecoveryDone, kImuChecked, kConsole, kImuCalibrated };
struct ServiceEvent {
    ServiceEventType type{};
    std::uint32_t token = 0;
    bool ok = true;
    StopCause cause = StopCause::kNone;
    ConsoleRequest console = ConsoleRequest::kWalk;
    WalkPlan plan{};
    std::uint16_t steps = 0;
    WalkEndReason end = WalkEndReason::kNone;
    WalkArmStyle walk_arms = WalkArmStyle::kSwing;
};
struct ImuSummary {
    bool valid = false, mapping_checked = false, calibrating = false, z_up = false;
    float roll_deg = 0, pitch_deg = 0, gyro_dps = 0, gravity_g = 0;
    std::uint64_t sample_ms = 0;
    std::uint32_t failure_count = 0;
};
struct ModeFacts {
    std::uint64_t now_ms = 0;
    std::uint32_t heartbeat = 0;
    ImuSummary imu;
    bool character_busy = false, legs_playing = false, legs_ready = false;
    bool nfc_suspended = false, emotion_arrived = false;
};
enum class ModeActionType { kService, kBeginLegs, kStopLegs, kReleaseUpper,
    kRestoreUpper, kSuspendNfc, kResumeNfc, kIdleOff, kIdleOn, kDropCommand, kWalkLevelDone, kWalkCheckDone,
    kWalkPreLevelFailed, kRecoveryExhausted, kRejected };
struct ModeAction { ModeActionType type{}; ServiceRequest request{}; };
struct ModeActions {
    std::array<ModeAction, 64> items{};
    std::size_t size = 0;
    void add(ModeActionType type) { items[size++] = {type, {}}; }
};
// Main-loop-owned, caller-clocked policy. No tasks, I/O, allocation or ESP headers.
// Service replies carry transaction tokens: stale replies cannot grant a bus lease.
class RobotModeMachine {
public:
    explicit RobotModeMachine(const ModeConfig& config = {}) : config_(config) {}
    ModeActions update(const ModeFacts& facts, const ServiceEvent* events = nullptr, std::size_t count = 0);
    // Main-loop callers enqueue requests for the next update().
    void requestWalk(const WalkPlan& plan, WalkArmStyle arms = WalkArmStyle::kSwing);
    void requestStopWalk();
    RobotMode mode() const { return mode_; }
    ModeStage stage() const { return stage_; }
    BusOwner owner() const { return owner_; }
    StopCause cause() const { return cause_; }
    WalkArmStyle walkArmStyle() const { return walk_arm_style_; }
    bool acceptsEmotions() const { return mode_ == RobotMode::kEmotion; }
    // Continue an in-flight emotion ONLY while waiting for it to finish.
    bool updatesCharacter() const { return mode_ == RobotMode::kEmotion ||
        (mode_ == RobotMode::kTransition && stage_ == ModeStage::kBusy); }
    static const char* name(RobotMode);
    static const char* name(ModeStage);
    static const char* name(BusOwner);
    static const char* name(StopCause);
private:
    void request(ServiceOp, ModeActions&);
    void stage(ModeStage, std::uint64_t);
    void stop(StopCause, const ModeFacts&, ModeActions&, bool service_released = false);
    void emotion(const ModeFacts&, ModeActions&, bool begin_legs, bool restore_upper);
    void event(const ServiceEvent&, const ModeFacts&, ModeActions&);
    struct WalkRequest { WalkPlan plan; WalkArmStyle arms; };
    void beginWalk(const WalkRequest&, const ModeFacts&, ModeActions&);
    void stopWalk(const ModeFacts&, ModeActions&);
    bool uprightForRecovery(const ModeFacts&) const;
    bool quietForLevel(const ModeFacts&);
    void autoLevel(const ModeFacts&, ModeActions&);
    void resetLevel(ModeActions&);
    void checkMapping(const ModeFacts&, ModeActions&);
    ModeConfig config_;
    std::optional<WalkRequest> walk_request_;
    WalkArmStyle walk_arm_style_ = WalkArmStyle::kSwing;
    WalkPlan pending_plan_{};
    bool stop_walk_request_ = false, cancel_pending_ = false;
    RobotMode mode_ = RobotMode::kBoot;
    ModeStage stage_ = ModeStage::kBootStand;
    BusOwner owner_ = BusOwner::kService;
    StopCause cause_ = StopCause::kNone;
    std::uint32_t token_ = 0, heartbeat_ = 0, imu_failures_ = 0, check_misses_ = 0;
    std::uint64_t since_ = 0, started_ = 0, heartbeat_at_ = 0, stopped_at_ = 0;
    std::uint64_t invalid_at_ = 0, upright_at_ = 0, check_at_ = 0, walk_level_at_ = 0;
    std::uint8_t auto_recover_failures_ = 0;
    bool initialized_ = false, previous_ready_ = false, invalid_ = false, upright_ = false;
    bool checking_ = false, confirm_pending_ = false, mapping_confirmed_ = false, manual_ = false;
    bool level_pending_ = false;
    std::uint32_t level_seq_ = 0;
    std::uint64_t level_at_ = 0, quiet_at_ = 0;
    bool quiet_ = false;
    float quiet_min_[3]{}, quiet_max_[3]{};
};
}  // namespace tilt::locomotion
