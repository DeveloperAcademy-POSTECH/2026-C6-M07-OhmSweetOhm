#include "locomotion/RobotModeMachine.h"
#include <algorithm>
#include <cmath>

namespace tilt::locomotion {
void RobotModeMachine::stage(ModeStage value, std::uint64_t now) { stage_ = value; since_ = now; }
void RobotModeMachine::request(ServiceOp op, ModeActions& out) {
    if (++token_ == 0) ++token_;
    ServiceRequest request{op, token_};
    if (op == ServiceOp::kWalk) request.plan = pending_plan_;
    out.items[out.size++] = {ModeActionType::kService, request};
}
bool RobotModeMachine::levelStill(const ModeFacts& f) const {
    return f.imu.valid && f.now_ms >= f.imu.sample_ms &&
        f.now_ms - f.imu.sample_ms <= config_.heartbeat_timeout_ms &&
        std::isfinite(f.imu.roll_deg) && std::isfinite(f.imu.pitch_deg) && std::isfinite(f.imu.gyro_dps) &&
        std::fabs(f.imu.roll_deg) <= config_.release_level_deg &&
        std::fabs(f.imu.pitch_deg) <= config_.release_level_deg && f.imu.gyro_dps <= config_.release_still_dps;
}
bool RobotModeMachine::quietForLevel(const ModeFacts& f) {
    const float v[3] = {f.imu.roll_deg, f.imu.pitch_deg, f.imu.gyro_dps};
    const bool usable = f.imu.valid && f.now_ms >= f.imu.sample_ms &&
        f.now_ms - f.imu.sample_ms <= config_.heartbeat_timeout_ms &&
        std::isfinite(v[0]) && std::isfinite(v[1]) && std::isfinite(v[2]) &&
        std::fabs(v[0]) <= config_.level_max_tilt_deg && std::fabs(v[1]) <= config_.level_max_tilt_deg;
    if (!usable) { quiet_ = false; return false; }
    bool restart = !quiet_;
    if (!restart) {
        float lo[3], hi[3];
        for (int i = 0; i < 3; ++i) { lo[i] = std::min(quiet_min_[i], v[i]); hi[i] = std::max(quiet_max_[i], v[i]); }
        restart = hi[0] - lo[0] > config_.level_quiet_tilt_deg || hi[1] - lo[1] > config_.level_quiet_tilt_deg ||
            hi[2] - lo[2] > config_.level_quiet_rate_dps;
        if (!restart) for (int i = 0; i < 3; ++i) { quiet_min_[i] = lo[i]; quiet_max_[i] = hi[i]; }
    }
    if (restart) {
        quiet_ = true; quiet_at_ = f.now_ms;
        for (int i = 0; i < 3; ++i) quiet_min_[i] = quiet_max_[i] = v[i];
    }
    return f.now_ms - quiet_at_ >= config_.level_quiet_ms;
}
// Console 'L' then 'k', automated: wait until quiet, level-calibrate, then let
// checkMapping confirm. A rejected/unconfirmed calibration is redone.
void RobotModeMachine::autoLevel(const ModeFacts& f, ModeActions& out, bool allowed) {
    switch (level_state_) {
        case LevelState::kIdle:
            if (!allowed || f.imu.calibrating || confirm_pending_) { quiet_ = false; return; }
            if (!quietForLevel(f)) return;
            if (++level_seq_ == 0) ++level_seq_;
            out.items[out.size++] = {ModeActionType::kService, {ServiceOp::kCalibrate, level_seq_}};
            level_state_ = LevelState::kCalibrating; level_at_ = f.now_ms; quiet_ = checking_ = false;
            return;
        case LevelState::kCalibrating:
            if (f.now_ms - level_at_ >= config_.level_timeout_ms) level_state_ = LevelState::kIdle;
            return;
        case LevelState::kCalibrated:
            if (!levelReady(f) && !confirm_pending_ && f.now_ms - level_at_ >= config_.level_check_ms) {
                level_state_ = LevelState::kIdle; quiet_ = false;
            }
            return;
    }
}
bool RobotModeMachine::levelReady(const ModeFacts& f) const {
    return level_state_ == LevelState::kCalibrated && f.imu.mapping_checked && !confirm_pending_ && !f.imu.calibrating;
}
void RobotModeMachine::resetLevel() { level_state_ = LevelState::kIdle; quiet_ = checking_ = false; }
void RobotModeMachine::stop(StopCause cause, const ModeFacts& f, ModeActions& out, bool released) {
    if (mode_ != RobotMode::kEStop) {
        mode_ = RobotMode::kEStop; cause_ = cause; stopped_at_ = f.now_ms;
        still_ = manual_ = checking_ = confirm_pending_ = false;
        out.add(ModeActionType::kReleaseUpper); out.add(ModeActionType::kIdleOff);
        out.add(ModeActionType::kResumeNfc);
        if (owner_ == BusOwner::kEmotion) {
            out.add(ModeActionType::kStopLegs);
            owner_ = BusOwner::kService;
            request(ServiceOp::kStop, out); stage(ModeStage::kSyncStop, f.now_ms);
        } else if (owner_ == BusOwner::kService && !released) {
            request(ServiceOp::kStop, out); stage(ModeStage::kStopRelease, f.now_ms);
        } else {
            if (released) out.add(ModeActionType::kStopLegs);
            owner_ = BusOwner::kNone; stage(ModeStage::kStable, f.now_ms);
        }
    } else {
        // A second, non-tilt fault must never inherit tilt's automatic recovery.
        if (cause != StopCause::kTilt && cause != StopCause::kNone) { cause_ = cause; manual_ = false; }
        if (released && owner_ == BusOwner::kService) {
            out.add(ModeActionType::kStopLegs);
            owner_ = BusOwner::kNone; stage(ModeStage::kStable, f.now_ms);
        }
    }
}
void RobotModeMachine::emotion(const ModeFacts& f, ModeActions& out, bool begin, bool restore) {
    owner_ = BusOwner::kEmotion; mode_ = RobotMode::kEmotion; cause_ = StopCause::kNone;
    walk_arm_style_ = WalkArmStyle::kSwing;
    stage(ModeStage::kStable, f.now_ms);
    if (begin) out.add(ModeActionType::kBeginLegs);
    if (restore) out.add(ModeActionType::kRestoreUpper);
    out.add(ModeActionType::kResumeNfc); out.add(ModeActionType::kIdleOn);
    previous_ready_ = false; invalid_ = false;
}
void RobotModeMachine::checkMapping(const ModeFacts& f, ModeActions& out) {
    const std::uint32_t new_failures = f.imu.failure_count - imu_failures_;
    imu_failures_ = f.imu.failure_count;
    // BOOT/recovery settle confirm only after their own fresh 'L'.
    const bool auto_stage = stage_ == ModeStage::kBootSettle || stage_ == ModeStage::kRecoverySettle;
    const bool allowed = mode_ == RobotMode::kEmotion || auto_stage;
    if (!allowed || (auto_stage && level_state_ != LevelState::kCalibrated) || !stand_known_ || f.character_busy || f.legs_playing || f.imu.calibrating || f.imu.mapping_checked || confirm_pending_ ||
        f.now_ms - stand_at_ < config_.settle_ms) {
        checking_ = false; return;
    }
    // An isolated IMU read failure (e.g. shared I2C with NFC) does not restart
    // the window; more than check_max_misses in one window does.
    if (new_failures > 0 || !f.imu.valid) {
        check_misses_ += std::max<std::uint32_t>(1, new_failures);
        if (!checking_ || check_misses_ > config_.check_max_misses) checking_ = false;
        return;
    }
    const bool good = levelStill(f) && f.imu.z_up &&
        f.imu.gyro_dps <= config_.imu_check_still_dps &&
        std::fabs(f.imu.roll_deg) <= config_.imu_check_level_deg && std::fabs(f.imu.pitch_deg) <= config_.imu_check_level_deg &&
        std::isfinite(f.imu.gravity_g) && f.imu.gravity_g >= config_.imu_check_gravity_min && f.imu.gravity_g <= config_.imu_check_gravity_max;
    // Real motion (tilt, rate, gravity) always restarts the window.
    if (!good) { checking_ = false; return; }
    if (!checking_) { checking_ = true; check_at_ = f.now_ms; check_misses_ = 0; }
    if (f.now_ms - check_at_ >= config_.check_window_ms) {
        // Mapping requests are independent of UART handoff transaction tokens.
        out.items[out.size++] = {ModeActionType::kService, {ServiceOp::kConfirmMapping, 0, f.imu.failure_count}};
        confirm_pending_ = true; checking_ = false;
    }
}
void RobotModeMachine::requestWalk(const WalkPlan& plan, WalkArmStyle arms) {
    walk_request_ = WalkRequest{plan, arms};
}
void RobotModeMachine::requestStopWalk() { stop_walk_request_ = true; }

void RobotModeMachine::beginWalk(const WalkRequest& walk, const ModeFacts& f, ModeActions& out) {
    // Walk starts immediately from the BOOT/recovery IMU check (automatic L -> k).
    if (mode_ != RobotMode::kEmotion || !f.imu.valid || !f.imu.mapping_checked || f.imu.calibrating) {
        out.add(ModeActionType::kRejected);
        return;
    }
    walk_arm_style_ = walk.arms;
    const auto& plan = walk.plan;
    pending_plan_ = plan;
    pending_plan_.steps = std::min(plan.steps, config_.walk_max_steps);
    if (plan.steps > 0 && pending_plan_.max_ms == 0) pending_plan_.max_ms = config_.walk_default_max_ms;
    cancel_pending_ = false;
    mode_ = RobotMode::kTransition;
    stage(ModeStage::kBusy, f.now_ms);
}

void RobotModeMachine::stopWalk(const ModeFacts& f, ModeActions& out) {
    if (mode_ == RobotMode::kWalk) {
        out.items[out.size++] = {ModeActionType::kService, {ServiceOp::kStopWalk}};
    } else if (mode_ == RobotMode::kTransition && (stage_ == ModeStage::kBusy || stage_ == ModeStage::kNfc)) {
        emotion(f, out, false, false);
        out.add(ModeActionType::kRejected);
    } else if (mode_ == RobotMode::kTransition && (stage_ == ModeStage::kPose || stage_ == ModeStage::kStart)) {
        cancel_pending_ = true;
    } else {
        out.add(ModeActionType::kRejected);
    }
}

void RobotModeMachine::event(const ServiceEvent& e, const ModeFacts& f, ModeActions& out) {
    if (e.type == ServiceEventType::kEStop) { stop(e.cause, f, out, e.ok && owner_ == BusOwner::kService); return; }
    if (e.type == ServiceEventType::kImuChecked) { confirm_pending_ = false; return; }
    if (e.type == ServiceEventType::kImuCalibrated) {
        if (level_state_ == LevelState::kCalibrating && e.token == level_seq_) {
            level_state_ = e.ok ? LevelState::kCalibrated : LevelState::kIdle;
            level_at_ = f.now_ms; checking_ = quiet_ = false;
        }
        return;
    }
    if (e.type == ServiceEventType::kConsole) {
        switch (e.console) {
            case ConsoleRequest::kEStop: stop(StopCause::kConsole, f, out); break;
            case ConsoleRequest::kRecover:
                if (mode_ == RobotMode::kEStop && stage_ == ModeStage::kStable && levelStill(f)) manual_ = true;
                else out.add(ModeActionType::kRejected);
                break;
            case ConsoleRequest::kWalk: beginWalk({e.plan, e.walk_arms}, f, out); break;
            case ConsoleRequest::kWalkAction:
            case ConsoleRequest::kWalkActionNoArms: out.add(ModeActionType::kRejected); break; // Main supplies the action plan.
            case ConsoleRequest::kStopWalk: stopWalk(f, out); break;
            case ConsoleRequest::kStop: break; // Service handles x only while walking.
        }
        return;
    }
    if (e.type == ServiceEventType::kBootDone && mode_ == RobotMode::kBoot && stage_ == ModeStage::kBootStand) {
        if (!e.ok) stop(StopCause::kBoot, f, out);
        else { stand_known_ = true; stand_at_ = f.now_ms; stage(ModeStage::kBootSettle, f.now_ms); resetLevel(); }
        return;
    }
    if (e.type == ServiceEventType::kWalkFinished && mode_ == RobotMode::kWalk) {
        mode_ = RobotMode::kTransition; request(ServiceOp::kRelease, out); stage(ModeStage::kWalkRelease, f.now_ms); return;
    }
    if (e.token != token_) return;
    if (e.type == ServiceEventType::kReleased) {
        if (!e.ok) { stop(StopCause::kProtocol, f, out); return; }
        switch (stage_) {
            case ModeStage::kBootRelease: emotion(f, out, true, false); break;
            case ModeStage::kRecoveryRelease: emotion(f, out, true, true); break;
            case ModeStage::kWalkRelease: case ModeStage::kCancelRelease:
                // UART release is acknowledged: reacquire from encoder pose even
                // if emotion initialization failed earlier or the cached pose is stale.
                emotion(f, out, true, false); break;
            case ModeStage::kStopRelease: case ModeStage::kSyncStop:
                if (stage_ == ModeStage::kStopRelease) out.add(ModeActionType::kStopLegs);
                owner_ = BusOwner::kNone; stage(ModeStage::kStable, f.now_ms); break;
            default: break;
        }
    } else if (e.type == ServiceEventType::kPoseChecked && stage_ == ModeStage::kPose) {
        if (!e.ok || cancel_pending_) { request(ServiceOp::kRelease, out); stage(ModeStage::kCancelRelease, f.now_ms); }
        else { request(ServiceOp::kWalk, out); stage(ModeStage::kStart, f.now_ms); }
    } else if (e.type == ServiceEventType::kWalkStarted && stage_ == ModeStage::kStart) {
        if (!e.ok) { request(ServiceOp::kRelease, out); stage(ModeStage::kCancelRelease, f.now_ms); }
        else {
            mode_ = RobotMode::kWalk;
            stage(ModeStage::kStable, f.now_ms);
            if (cancel_pending_) stopWalk(f, out);
        }
    } else if (e.type == ServiceEventType::kRecoveryDone && stage_ == ModeStage::kRecovery) {
        if (!e.ok) { mode_ = RobotMode::kTransition; stop(StopCause::kBoot, f, out); }
        else { stand_known_ = true; stand_at_ = f.now_ms; stage(ModeStage::kRecoverySettle, f.now_ms); resetLevel(); }
    }
}
ModeActions RobotModeMachine::update(const ModeFacts& f, const ServiceEvent* events, std::size_t n) {
    ModeActions out;
    if (!initialized_) { initialized_ = true; started_ = since_ = heartbeat_at_ = f.now_ms; heartbeat_ = f.heartbeat; }
    if (heartbeat_ != f.heartbeat) { heartbeat_ = f.heartbeat; heartbeat_at_ = f.now_ms; }
    // Safety events precede all normal requests in a batch (SPACE wins over w/r).
    bool emergency_batch = false;
    for (std::size_t i = 0; i < n; ++i) if (events[i].type == ServiceEventType::kEStop ||
        (events[i].type == ServiceEventType::kConsole && events[i].console == ConsoleRequest::kEStop)) {
        event(events[i], f, out); emergency_batch = true;
    }
    if (!emergency_batch) {
        if (walk_request_) beginWalk(*walk_request_, f, out);
        // Apply a pending stop before a pose/start acknowledgement in this batch.
        if (stop_walk_request_) stopWalk(f, out);
        for (std::size_t i = 0; i < n; ++i) event(events[i], f, out);
    }
    walk_request_.reset();
    stop_walk_request_ = false;
    if (mode_ != RobotMode::kEStop) {
        const auto heartbeat_limit = (stage_ == ModeStage::kBootStand || stage_ == ModeStage::kRecovery || stage_ == ModeStage::kPose)
            ? config_.io_operation_heartbeat_ms : config_.heartbeat_timeout_ms;
        if (f.now_ms - heartbeat_at_ > heartbeat_limit) stop(StopCause::kHeartbeat, f, out);
        else if (f.imu.valid && (std::fabs(f.imu.roll_deg) > config_.emergency_tilt_deg ||
                 std::fabs(f.imu.pitch_deg) > config_.emergency_tilt_deg)) stop(StopCause::kTilt, f, out);
        else if (mode_ == RobotMode::kEmotion || mode_ == RobotMode::kWalk || mode_ == RobotMode::kTransition) {
            if (!f.imu.valid || f.now_ms - f.imu.sample_ms > config_.heartbeat_timeout_ms) {
                if (!invalid_) { invalid_ = true; invalid_at_ = f.now_ms; }
                if (mode_ == RobotMode::kWalk || f.now_ms - invalid_at_ >= config_.imu_invalid_estop_ms) stop(StopCause::kImu, f, out);
            } else invalid_ = false;
            if (owner_ == BusOwner::kEmotion && previous_ready_ && !f.legs_ready) stop(StopCause::kServo, f, out);
        }
    }
    if (f.emotion_arrived && !acceptsEmotions()) out.add(ModeActionType::kDropCommand);
    checkMapping(f, out);
    const auto elapsed = f.now_ms - since_;
    if (stage_ == ModeStage::kBootRelease && elapsed >= config_.bus_ack_timeout_ms) stop(StopCause::kProtocol, f, out);
    // The settle stage has its own deadline below; the boot guard covers arm/stand.
    if (mode_ == RobotMode::kBoot && stage_ == ModeStage::kBootStand && f.now_ms - started_ >= config_.boot_timeout_ms)
        stop(StopCause::kBoot, f, out);
    if (stage_ == ModeStage::kBootSettle || stage_ == ModeStage::kRecoverySettle) {
        // Walk readiness is settled here, before any emotion can shake the body:
        // keep retrying the IMU check and release as soon as it passes.
        // A failed check disables walking, never blocks emotion boot.
        // Automatic 'L' -> 'k' while no emotion can shake the body.
        const auto since_stand = f.now_ms - stand_at_;
        autoLevel(f, out, since_stand >= config_.settle_ms);
        const bool ready = levelReady(f) && since_stand >= config_.settle_ms;
        if (ready || since_stand >= config_.settle_ms + config_.boot_check_timeout_ms) {
            const bool recovery = stage_ == ModeStage::kRecoverySettle;
            if (!ready) out.add(ModeActionType::kImuCheckFailed);
            resetLevel();
            request(ServiceOp::kRelease, out);
            stage(recovery ? ModeStage::kRecoveryRelease : ModeStage::kBootRelease, f.now_ms);
        }
    } else if (mode_ == RobotMode::kWalk && pending_plan_.max_ms > 0) {
        const auto watchdog_ms = std::uint64_t{pending_plan_.max_ms} +
            config_.walk_stop_timeout_ms + config_.walk_watchdog_margin_ms;
        if (elapsed >= watchdog_ms) stop(StopCause::kProtocol, f, out);
    } else if (mode_ == RobotMode::kTransition) {
        switch (stage_) {
            case ModeStage::kBusy:
                if (!f.character_busy && !f.legs_playing) {
                    if (!config_.ear_idle_in_walk) out.add(ModeActionType::kIdleOff);
                    out.add(ModeActionType::kRestoreUpper); out.add(ModeActionType::kSuspendNfc); stage(ModeStage::kNfc, f.now_ms);
                } else if (elapsed >= config_.busy_timeout_ms) { emotion(f, out, false, false); out.add(ModeActionType::kRejected); }
                break;
            case ModeStage::kNfc:
                // No extra IMU wait: the pose check is requested as soon as NFC is paused.
                if (f.nfc_suspended) {
                    // Main stops character.update before dispatching this lease.
                    owner_ = BusOwner::kService; request(ServiceOp::kCheckPose, out); stage(ModeStage::kPose, f.now_ms);
                } else if (elapsed >= config_.nfc_ack_timeout_ms) { emotion(f, out, false, false); out.add(ModeActionType::kRejected); }
                break;
            case ModeStage::kRecovery:
                if (elapsed >= config_.stand_timeout_ms) { mode_ = RobotMode::kTransition; stop(StopCause::kBoot, f, out); }
                break;
            default:
                // Without a release acknowledgement we cannot safely resume the old writer.
                if (elapsed >= config_.bus_ack_timeout_ms) stop(StopCause::kProtocol, f, out);
                break;
        }
    }
    if (mode_ == RobotMode::kEStop) {
        if (levelStill(f)) { if (!still_) { still_ = true; still_at_ = f.now_ms; } }
        else { still_ = manual_ = false; }
        if (stage_ == ModeStage::kStable && owner_ == BusOwner::kNone &&
            (cause_ == StopCause::kTilt || manual_) && still_ &&
            f.now_ms - stopped_at_ >= config_.release_wait_ms && f.now_ms - still_at_ >= config_.release_hold_ms) {
            owner_ = BusOwner::kService; mode_ = RobotMode::kTransition;
            request(ServiceOp::kRecover, out); stage(ModeStage::kRecovery, f.now_ms);
            manual_ = still_ = false; checking_ = confirm_pending_ = false;
        }
    }
    previous_ready_ = f.legs_ready && owner_ == BusOwner::kEmotion;
    return out;
}
const char* RobotModeMachine::name(RobotMode v) { switch(v) {
    case RobotMode::kBoot:return "BOOT"; case RobotMode::kEmotion:return "EMOTION"; case RobotMode::kWalk:return "WALK";
    case RobotMode::kTransition:return "TRANSITION"; case RobotMode::kEStop:return "E-STOP"; } return "?"; }
const char* RobotModeMachine::name(BusOwner v) { switch(v) {
    case BusOwner::kNone:return "none"; case BusOwner::kService:return "service"; case BusOwner::kEmotion:return "emotion"; } return "?"; }
const char* RobotModeMachine::name(StopCause v) { switch(v) {
    case StopCause::kNone:return "none"; case StopCause::kTilt:return "tilt"; case StopCause::kConsole:return "console";
    case StopCause::kServo:return "servo"; case StopCause::kImu:return "IMU"; case StopCause::kHeartbeat:return "heartbeat";
    case StopCause::kBoot:return "boot/recovery"; case StopCause::kProtocol:return "handoff/queue"; } return "?"; }
const char* RobotModeMachine::name(ModeStage v) { switch(v) {
#define STAGE(x) case ModeStage::k##x: return #x
    STAGE(BootStand); STAGE(BootSettle); STAGE(BootRelease); STAGE(Stable); STAGE(Busy); STAGE(Nfc);
    STAGE(Pose); STAGE(Start); STAGE(WalkRelease); STAGE(CancelRelease); STAGE(StopRelease); STAGE(SyncStop);
    STAGE(Recovery); STAGE(RecoverySettle); STAGE(RecoveryRelease);
#undef STAGE
    } return "?"; }
}  // namespace tilt::locomotion
