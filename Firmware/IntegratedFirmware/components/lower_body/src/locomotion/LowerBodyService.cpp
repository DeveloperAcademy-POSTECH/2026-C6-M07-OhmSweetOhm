#include "locomotion/LowerBodyService.h"
#include <algorithm>
#include <cmath>
#include <limits>
#include "esp_timer.h"

namespace tilt::locomotion {
namespace {
std::uint64_t nowMs() { return static_cast<std::uint64_t>(esp_timer_get_time() / 1000); }
constexpr float kDegrees = 57.2957795f;
std::uint16_t reportedSteps(const RockingStepper& gait) {
    return std::min<std::uint32_t>(gait.steps(), std::numeric_limits<std::uint16_t>::max());
}
}
LowerBodyService::LowerBodyService(runtime::LowerBodyRuntime& runtime, diagnostics::TaggedLog& log,
    const ModeConfig& config, ReadBytes read)
    : runtime_(runtime), log_(log), config_(config),
      loco_(runtime, WalkSafetyConfig{config.emergency_tilt_deg * DEG2RAD}), console_(loco_, log), read_(read) {
    console_.setModeSink(this);
}
runtime::StartupResult LowerBodyService::initialize(i2c_master_bus_t* sensor_bus) {
    runtime_.controller().configure(LocomotionRuntime::defaultControllerConfig());
    // The shared IMU can still qualify recovery when the servo startup checks fail.
    startup_ = runtime_.initialize(sensor_bus != nullptr, sensor_bus, true);
    if (startup_.bus_error != ESP_OK) owns_ = false;
    console_.printStartup(startup_);
    return startup_;
}
bool LowerBodyService::start() {
    if (task_) return false;
    requests_ = xQueueCreate(16, sizeof(Message)); events_ = xQueueCreate(16, sizeof(ServiceEvent));
    if (!requests_ || !events_) {
        if (requests_) vQueueDelete(requests_);
        if (events_) vQueueDelete(events_);
        requests_ = events_ = nullptr; return false;
    }
    if (xTaskCreatePinnedToCore(entry, "lower_body", config_.service_stack_bytes, this,
        config_.service_priority, &task_, config_.service_core) == pdPASS) return true;
    vQueueDelete(requests_); vQueueDelete(events_); requests_ = events_ = nullptr; return false;
}
bool LowerBodyService::send(const ServiceRequest& r) {
    Message m; m.request = r;
    return requests_ && xQueueSend(requests_, &m, 0) == pdTRUE;
}
bool LowerBodyService::poll(ServiceEvent& e) { return events_ && xQueueReceive(events_, &e, 0) == pdTRUE; }
bool LowerBodyService::context(RobotMode mode, ModeStage stage, BusOwner owner, StopCause cause, bool stationary) {
    Message m; m.request.op = ServiceOp::kContext;
    m.mode = mode; m.stage = stage; m.owner = owner; m.cause = cause; m.stationary = stationary;
    if (context_sent_ && sent_context_.mode == mode && sent_context_.stage == stage && sent_context_.owner == owner &&
        sent_context_.cause == cause && sent_context_.stationary == stationary) return true;
    if (!requests_ || xQueueSend(requests_, &m, 0) != pdTRUE) return false;
    sent_context_ = m; context_sent_ = true; return true;
}
ImuSummary LowerBodyService::imu() const {
    portENTER_CRITICAL(&imu_mux_); const auto result = summary_; portEXIT_CRITICAL(&imu_mux_); return result;
}
WalkSnapshot LowerBodyService::walk() const {
    portENTER_CRITICAL(&walk_mux_); const auto result = walk_summary_; portEXIT_CRITICAL(&walk_mux_); return result;
}
void LowerBodyService::snapshotWalk() {
    WalkSnapshot result;
    result.active = work_ == Work::kWalking || work_ == Work::kFinishing;
    if (result.active) {
        const auto& gait = loco_.supervisor().stepper();
        result.phase = gait.phase(); result.stance = gait.stance();
        result.steps = reportedSteps(gait); result.stopping = gait.stopRequested();
        result.head_pitch_deg = loco_.supervisor().experiment().walk_head_pitch_deg;
    }
    result.sample_ms = nowMs();
    portENTER_CRITICAL(&walk_mux_); walk_summary_ = result; portEXIT_CRITICAL(&walk_mux_);
}
void LowerBodyService::snapshot() {
    const auto& s = runtime_.imuProcessor().sample();
    const auto& raw = runtime_.imuProcessor().robotRaw();
    ImuSummary result;
    if (!s.valid) ++imu_failures_;
    result.failure_count = imu_failures_;
    result.valid = s.valid; result.mapping_checked = loco_.mappingCheckedThisBoot(); result.calibrating = loco_.calibrating();
    result.roll_deg = s.roll_rad * kDegrees; result.pitch_deg = s.pitch_rad * kDegrees;
    result.gyro_dps = std::max({std::fabs(s.gyro_rad_s[0]), std::fabs(s.gyro_rad_s[1]), std::fabs(s.gyro_rad_s[2])}) * kDegrees;
    const float ax = accel_to_g(raw.ax), ay = accel_to_g(raw.ay), az = accel_to_g(raw.az);
    result.gravity_g = std::sqrt(ax*ax + ay*ay + az*az); result.z_up = az > 0;
    result.sample_ms = static_cast<std::uint64_t>(runtime_.imuReadObservation().finished_us / 1000);
    portENTER_CRITICAL(&imu_mux_); summary_ = result; portEXIT_CRITICAL(&imu_mux_);
}
void LowerBodyService::emit(ServiceEvent e) {
    if (xQueueSend(events_, &e, 0) == pdTRUE) return;
    // Never lose a fault behind a full queue, nor block the control task on logs/main.
    if (owns_) loco_.eStop("event queue overflow");
    owns_ = false; blocked_ = pending_fault_ = true; work_ = Work::kPassive; fault_cause_ = StopCause::kProtocol;
}
void LowerBodyService::fault(StopCause cause) {
    if (blocked_) {
        if (cause == StopCause::kConsole) { fault_cause_ = cause; emit({ServiceEventType::kEStop, 0, false, cause}); }
        return;
    }
    const bool released = owns_;
    if (owns_) {
        const auto report = loco_.eStop(RobotModeMachine::name(cause));
        console_.printStop(report.reason, report.torque_off);
    }
    owns_ = false; work_ = Work::kPassive; blocked_ = true; fault_cause_ = cause;
    emit({ServiceEventType::kEStop, 0, released, cause});
}
bool LowerBodyService::beginStand(bool recovery) {
    if (startup_.bus_error != ESP_OK) return false;
    owns_ = true; blocked_ = false; fault_cause_ = StopCause::kNone; recovery_ = recovery;
    work_ = Work::kPassive; reset_clock_ = true;
    if (recovery) loco_.invalidateMappingCheck();
    if (recovery && runtime_.disarm() != ESP_OK) return false;
    if (!runtime_.setSoftStart({recovery, config_.soft_start_p})) return false;
    const auto report = loco_.armWithServoProfile();
    if (report.armed.error != ESP_OK || report.acceleration.error != ESP_OK) {
        log_.logLine(diagnostics::Tag::kInfo, "arm/profile failed: arm=%s profile=%s", esp_err_to_name(report.armed.error),
                     esp_err_to_name(report.acceleration.error)); return false;
    }
    for (const int j : ACTIVE_JOINT) {
        const auto& a = report.acceleration.after_policy[j];
        log_.logLine(diagnostics::Tag::kInfo, "armed %s reg85/reg41=%u/%u (volatile)", JOINT_NAME[j], unsigned(a.r85), unsigned(a.r41));
        if (a.r85 != 0 || a.r41 != 0) return false;
    }
    if (!loco_.beginStanding(true)) return false;
    work_ = Work::kStanding; stand_started_ = nowMs(); return true;
}
bool LowerBodyService::poseMatches() {
    if (!owns_) return false;
    const auto measured = runtime_.readPositions();
    if (!measured.complete()) return false;
    const auto target = standPose();
    for (int j = 0; j < NUM_JOINTS; ++j)
        if (!std::isfinite(measured.position_rad[j]) ||
            std::fabs(measured.position_rad[j] - target[j]) > config_.stand_tolerance_deg * DEG2RAD) return false;
    return true;
}
bool LowerBodyService::verifyProfile() {
    bool reapply = false;
    for (int j = 0; j < NUM_JOINTS; ++j) {
        if (!jointPresent(j)) continue;
        for (const std::uint8_t address : {std::uint8_t(85), std::uint8_t(41)}) {
            std::uint8_t value = 0, status = 0;
            if (runtime_.readRegister(j, address, &value, 1, &status) != ESP_OK || status != 0) return false;
            reapply |= value != 0;
        }
    }
    if (reapply) {
        log_.logLine(diagnostics::Tag::kInfo, "reapplying volatile reg85/reg41=0/0");
        if (runtime_.setAccelerationLimit(0, 0).error != ESP_OK) { fault(StopCause::kServo); return false; }
    }
    return true;
}
bool LowerBodyService::checkPose() {
    if (!poseMatches() || !verifyProfile()) return false;
    const auto& s = runtime_.imuProcessor().sample();
    const float rate = std::max({std::fabs(s.gyro_rad_s[0]), std::fabs(s.gyro_rad_s[1]), std::fabs(s.gyro_rad_s[2])}) * kDegrees;
    return s.valid && loco_.mappingCheckedThisBoot() && !loco_.calibrating() &&
        std::fabs(s.roll_rad) * kDegrees <= config_.imu_check_level_deg &&
        std::fabs(s.pitch_rad) * kDegrees <= config_.imu_check_level_deg && rate <= config_.imu_check_still_dps;
}
void LowerBodyService::handle(const Message& m) {
    const auto r = m.request;
    switch (r.op) {
        case ServiceOp::kContext: context_ = m; return;
        case ServiceOp::kStop:
            // Main has already stopped the emotion writer before sending this grant.
            if (startup_.bus_error == ESP_OK) loco_.eStop("mode manager stop");
            owns_ = false;
            blocked_ = true; work_ = Work::kPassive; emit({ServiceEventType::kReleased, r.token}); return;
        case ServiceOp::kRecover:
            operation_token_ = r.token;
            if (!beginStand(true)) { emit({ServiceEventType::kRecoveryDone, r.token, false}); }
            return;
        case ServiceOp::kConfirmMapping: {
            const bool ok = !blocked_ && r.imu_failures == imu_failures_ && !loco_.calibrating() && loco_.confirmMapping() == ImuEditResult::kOk;
            log_.logLine(diagnostics::Tag::kInfo, "automatic IMU mapping check: %s (no level calibration)", ok ? "confirmed" : "rejected");
            emit({ServiceEventType::kImuChecked, r.token, ok}); return;
        }
        case ServiceOp::kCalibrate: {
            // Automatic console 'L'. Clears this boot's mapping check until 'k' runs again.
            const bool ok = !blocked_ && loco_.startLevelCalibration() == ImuEditResult::kOk;
            log_.logLine(diagnostics::Tag::kInfo, "automatic level calibration: %s", ok ? "started (keep still ~1 s)" : "rejected");
            if (ok) { level_request_ = true; level_token_ = r.token; }
            else emit({ServiceEventType::kImuCalibrated, r.token, false});
            return;
        }
        case ServiceOp::kCancelCalibration:
            if (level_request_ && level_token_ == r.token) {
                loco_.cancelLevelCalibration();
                level_request_ = false;
            }
            return;
        case ServiceOp::kRelease:
            if (work_ == Work::kWalking || work_ == Work::kFinishing) { fault(StopCause::kProtocol); return; }
            // No more runtime.step/cycle/readRegister after this point.
            work_ = Work::kPassive; owns_ = false; emit({ServiceEventType::kReleased, r.token}); return;
        case ServiceOp::kCheckPose:
            if (blocked_) { emit({ServiceEventType::kPoseChecked, r.token, false}); return; }
            owns_ = true; work_ = Work::kHolding;
            loco_.cycleImuOnly(config_.period_ms);
            { const bool ok = checkPose(); reset_clock_ = true; emit({ServiceEventType::kPoseChecked, r.token, ok}); }
            return;
        case ServiceOp::kWalk: {
            const bool ok = owns_ && !blocked_ && loco_.startWalk(r.plan) == StartResult::kStarted;
            if (ok) { console_.printWalkStarted(); work_ = Work::kWalking; walk_stop_at_ = 0; reset_clock_ = true; }
            emit({ServiceEventType::kWalkStarted, r.token, ok}); return;
        }
        case ServiceOp::kStopWalk:
            if (work_ == Work::kWalking) loco_.requestGracefulStop();
            return;
    }
}
void LowerBodyService::modeRequest(ConsoleRequest r) {
    if (r == ConsoleRequest::kEStop) { fault(StopCause::kConsole); return; }
    if (r == ConsoleRequest::kStopWalk && context_.mode != RobotMode::kTransition) return;
    ServiceEvent e; e.type = ServiceEventType::kConsole; e.console = r; emit(e);
}
void LowerBodyService::walkRequest(const WalkPlan& plan) {
    ServiceEvent event{ServiceEventType::kConsole};
    event.console = ConsoleRequest::kWalk;
    event.plan = plan;
    emit(event);
}
bool LowerBodyService::imuEditAllowed() const {
    return work_ != Work::kWalking && work_ != Work::kFinishing && work_ != Work::kStanding &&
        (context_.mode == RobotMode::kEStop || (context_.mode == RobotMode::kEmotion && context_.stationary));
}
void LowerBodyService::printModeStatus(diagnostics::TaggedLog& log) const {
    log.logLine(diagnostics::Tag::kStatus, "robot=%s stage=%s cause=%s lease=%s UART-active=%d",
        RobotModeMachine::name(context_.mode), RobotModeMachine::name(context_.stage), RobotModeMachine::name(context_.cause),
        RobotModeMachine::name(context_.owner), int(owns_));
}
void LowerBodyService::run() {
    heartbeat_.fetch_add(1);
    if (startup_.error != ESP_OK || !beginStand(false)) emit({ServiceEventType::kBootDone, 0, false});
    TickType_t wake = xTaskGetTickCount();
    const auto period = std::max<TickType_t>(1, pdMS_TO_TICKS(config_.period_ms));
    auto last = esp_timer_get_time(); main_seen_at_ = nowMs();
    while (true) {
        vTaskDelayUntil(&wake, period);
        heartbeat_.fetch_add(1);
        auto now = esp_timer_get_time(); auto dt = std::max<std::uint32_t>(1, (now-last)/1000); last = now;
        loco_.observeLoop(static_cast<std::int64_t>(dt) * 1000);
        if (pending_fault_) {
            ServiceEvent e{ServiceEventType::kEStop, 0, true, fault_cause_};
            if (xQueueSend(events_, &e, 0) == pdTRUE) pending_fault_ = false;
        }
        Message m;
        for (unsigned i = 0; i < 16 && xQueueReceive(requests_, &m, 0) == pdTRUE; ++i) handle(m);
        if (reset_clock_) { wake = xTaskGetTickCount(); last = esp_timer_get_time(); dt = config_.period_ms; reset_clock_ = false; }
        std::uint8_t bytes[32]{}; const int count = read_ ? read_(bytes, sizeof(bytes)) : 0;
        console_.handleBytes(bytes, count > 0 ? std::min<std::size_t>(count, sizeof(bytes)) : 0);
        CycleReport report;
        if (owns_ && !blocked_ && (work_ == Work::kStanding || work_ == Work::kWalking) && !console_.cycleSuppressed()) {
            report = loco_.cycle(dt);
            console_.afterCycle(report, now);
            if (report.walk.plan_stop) {
                const auto& supervisor = loco_.supervisor();
                if (supervisor.endReason() == WalkEndReason::kPlanSteps)
                    log_.logLine(diagnostics::Tag::kInfo, "plan stop: steps=%u (target %u)",
                        unsigned(report.steps), unsigned(supervisor.plan().steps));
                else if (supervisor.endReason() == WalkEndReason::kPlanTime)
                    log_.logLine(diagnostics::Tag::kInfo, "plan stop: time %ums", unsigned(report.walk.walk_ms));
            }
            if (report.stop.stopped || report.idle.events.fault != runtime::ControlFault::kNone || report.idle.write_error != ESP_OK) {
                const auto cause = report.walk.fault == WalkFault::kTilt || report.idle.events.fault == runtime::ControlFault::kTilt ? StopCause::kTilt :
                    report.walk.fault == WalkFault::kImuInvalid ? StopCause::kImu : StopCause::kServo;
                fault(cause);
            } else if (work_ == Work::kStanding) {
                if (runtime_.controller().state() == runtime::ControllerState::kStanding && poseMatches()) {
                    if (!verifyProfile()) { fault(StopCause::kServo); continue; }
                    work_ = Work::kHolding;
                    emit({recovery_ ? ServiceEventType::kRecoveryDone : ServiceEventType::kBootDone, operation_token_});
                    reset_clock_ = true;
                } else if (nowMs() - stand_started_ >= config_.stand_timeout_ms) {
                    fault(StopCause::kBoot);
                }
            } else if (report.finished) {
                work_ = Work::kFinishing; walk_stop_at_ = nowMs();
            } else if (loco_.supervisor().stepper().stopRequested() || loco_.mode() == WalkMode::kReturning) {
                if (!walk_stop_at_) walk_stop_at_ = nowMs();
                else if (nowMs() - walk_stop_at_ >= config_.walk_stop_timeout_ms) fault(StopCause::kServo);
            }
        } else {
            report = loco_.cycleImuOnly(dt); console_.afterCycle(report, now);
        }
        if (level_request_ && report.calibration.completed) {
            level_request_ = false;
            const auto& c = report.calibration;
            const bool ok = !c.z_downward && std::isfinite(c.gravity_norm_g) &&
                c.gravity_norm_g >= config_.imu_check_gravity_min && c.gravity_norm_g <= config_.imu_check_gravity_max;
            log_.logLine(diagnostics::Tag::kInfo, "automatic level calibration: %s |g|=%.3f z-down=%d",
                ok ? "done" : "rejected", double(c.gravity_norm_g), int(c.z_downward));
            emit({ServiceEventType::kImuCalibrated, level_token_, ok});
        }
        if (owns_ && !blocked_ && work_ == Work::kFinishing) {
            if (poseMatches()) {
                work_ = Work::kHolding;
                const auto& supervisor = loco_.supervisor();
                ServiceEvent finished{ServiceEventType::kWalkFinished};
                finished.steps = reportedSteps(supervisor.stepper());
                finished.end = supervisor.endReason();
                emit(finished);
                reset_clock_ = true;
            } else if (nowMs() - walk_stop_at_ >= config_.walk_stop_timeout_ms) fault(StopCause::kServo);
        }
        snapshot();
        const auto s = imu();
        if (s.valid && (std::fabs(s.roll_deg) > config_.emergency_tilt_deg || std::fabs(s.pitch_deg) > config_.emergency_tilt_deg)) fault(StopCause::kTilt);
        const auto beat = main_heartbeat_.load();
        if (beat != main_seen_) { main_seen_ = beat; main_seen_at_ = nowMs(); }
        if (context_.mode != RobotMode::kBoot && nowMs() - main_seen_at_ > config_.heartbeat_timeout_ms) fault(StopCause::kHeartbeat);
        snapshotWalk();
        heartbeat_.fetch_add(1);
    }
}
}  // namespace tilt::locomotion
