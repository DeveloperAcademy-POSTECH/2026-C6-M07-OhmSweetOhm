#include "locomotion/RobotModeMachine.h"
#include <cassert>
#include <cstdio>
using namespace tilt::locomotion;
struct Harness {
    ModeConfig config;
    RobotModeMachine machine{config};
    ModeFacts facts;
    ModeActions actions;
    bool saw_calibrate = false, saw_confirm = false;
    std::uint32_t calibrate_token = 0; int calibrations = 0;
    Harness() { facts.imu = {true, true, false, true, 0, 0, 0, 1, 0}; }
    void ackNfc() {
        facts.nfc_suspended = true;
        tick();
        assert(machine.stage() == ModeStage::kWalkLevel && machine.owner() == BusOwner::kEmotion);
    }
    void beginLevel() {
        tick(config.level_quiet_ms);
        request(ServiceOp::kCalibrate);
        facts.imu.mapping_checked = false;
        facts.imu.calibrating = true;
    }
    void finishLevel(bool ok = true) {
        tick(1000); // The production IMU accumulates 100 samples.
        facts.imu.calibrating = false;
        event(ServiceEventType::kImuCalibrated, calibrate_token, ok);
        if (ok) {
            assert(machine.stage() == ModeStage::kWalkCheck && has(ModeActionType::kWalkLevelDone));
            assert(machine.owner() == BusOwner::kEmotion);
        }
    }
    void settle() {
        ackNfc();
        beginLevel();
        finishLevel();
        tick(config.check_window_ms);
        const auto check = request(ServiceOp::kConfirmMapping);
        assert(machine.stage() == ModeStage::kWalkCheck);
        facts.imu.mapping_checked = true;
        event(ServiceEventType::kImuChecked, check.token);
        assert(machine.stage() == ModeStage::kPose && has(ModeActionType::kWalkCheckDone));
    }
    void tick(unsigned ms = 10, const ServiceEvent* events = nullptr, std::size_t n = 0, bool beat = true) {
        facts.now_ms += ms; facts.imu.sample_ms = facts.now_ms; if (beat) ++facts.heartbeat;
        actions = machine.update(facts, events, n);
        for (std::size_t i=0; i<actions.size; ++i) {
            if (actions.items[i].type == ModeActionType::kService) {
                const auto op = actions.items[i].request.op;
                if (op == ServiceOp::kCalibrate) { saw_calibrate = true; calibrate_token = actions.items[i].request.token; ++calibrations; }
                if (op == ServiceOp::kConfirmMapping) saw_confirm = true;
            }
            if (actions.items[i].type == ModeActionType::kStopLegs) facts.legs_ready = facts.legs_playing = false;
            if (actions.items[i].type == ModeActionType::kBeginLegs) facts.legs_ready = true;
        }
    }
    bool has(ModeActionType type) const {
        for (std::size_t i=0;i<actions.size;++i) if (actions.items[i].type == type) return true;
        return false;
    }
    ServiceRequest request(ServiceOp op) const {
        for (std::size_t i=0;i<actions.size;++i) if (actions.items[i].type == ModeActionType::kService && actions.items[i].request.op == op)
            return actions.items[i].request;
        assert(false); return {};
    }
    void event(ServiceEventType type, std::uint32_t token=0, bool ok=true, StopCause cause=StopCause::kNone) {
        ServiceEvent e{type,token,ok,cause}; tick(10,&e,1);
    }
    void key(ConsoleRequest key) { ServiceEvent e; e.type = ServiceEventType::kConsole; e.console = key; tick(10,&e,1); }
    void boot(bool legs_ready = true) {
        event(ServiceEventType::kBootDone); assert(machine.stage()==ModeStage::kBootSettle);
        tick(config.settle_ms - 1);
        assert(machine.stage() == ModeStage::kBootSettle);
        tick(1);
        event(ServiceEventType::kReleased, request(ServiceOp::kRelease).token);
        assert(machine.mode() == RobotMode::kEmotion && machine.owner() == BusOwner::kEmotion);
        assert(has(ModeActionType::kBeginLegs) && !saw_calibrate && !saw_confirm);
        facts.legs_ready = legs_ready;
        tick();
    }
    void walk(const WalkPlan* plan = nullptr, WalkArmStyle arms = WalkArmStyle::kSwing) {
        if (plan) { machine.requestWalk(*plan, arms); tick(); }
        else key(ConsoleRequest::kWalk);
        assert(machine.stage()==ModeStage::kNfc);
        assert(has(ModeActionType::kRestoreUpper) && has(ModeActionType::kSuspendNfc));
        settle(); auto r=request(ServiceOp::kCheckPose);
        assert(machine.owner()==BusOwner::kService && !machine.updatesCharacter());
        event(ServiceEventType::kPoseChecked,r.token); r=request(ServiceOp::kWalk);
        if (plan) {
            assert(r.plan.steps == (plan->steps > config.walk_max_steps ? config.walk_max_steps : plan->steps));
            assert(r.plan.stride_mm == plan->stride_mm);
            assert(r.plan.max_ms == (plan->steps && !plan->max_ms ? config.walk_default_max_ms : plan->max_ms));
        } else {
            assert(r.plan.steps == 0 && r.plan.stride_mm == -1.0f && r.plan.max_ms == 0);
        }
        event(ServiceEventType::kWalkStarted,r.token);
        assert(machine.mode()==RobotMode::kWalk);
    }
    void stopped(StopCause cause) {
        event(ServiceEventType::kEStop,0,false,cause);
        acknowledgeStop();
    }
    void acknowledgeStop() {
        const auto r=request(ServiceOp::kStop); assert(machine.owner()==BusOwner::kService);
        event(ServiceEventType::kReleased,r.token); assert(machine.owner()==BusOwner::kNone);
        assert(machine.mode()==RobotMode::kEStop);
    }
    void beginRecovery() {
        tick(config.auto_recover_wait_ms);
        assert(machine.stage() == ModeStage::kRecovery);
        request(ServiceOp::kRecover);
    }
    void finishRecovery() {
        const int levels = calibrations;
        event(ServiceEventType::kRecoveryDone, request(ServiceOp::kRecover).token);
        assert(machine.stage() == ModeStage::kRecoverySettle);
        tick(config.recovery_settle_ms - 1);
        assert(machine.stage() == ModeStage::kRecoverySettle);
        tick(1);
        assert(machine.stage() == ModeStage::kRecoveryRelease);
        event(ServiceEventType::kReleased, request(ServiceOp::kRelease).token);
        assert(machine.acceptsEmotions() && has(ModeActionType::kBeginLegs) && has(ModeActionType::kRestoreUpper));
        assert(calibrations == levels && !saw_confirm);
        facts.emotion_arrived = true;
        tick();
        assert(!has(ModeActionType::kDropCommand));
        facts.emotion_arrived = false;
    }
};
void plannedWalk() {
    Harness h;
    h.boot();
    const WalkPlan plan{50, 15.0f};
    h.walk(&plan);
    h.machine.requestStopWalk();
    h.tick();
    assert(h.machine.mode() == RobotMode::kWalk && h.request(ServiceOp::kStopWalk).token == 0);
    ServiceEvent done{ServiceEventType::kWalkFinished};
    done.steps = 21;
    done.end = WalkEndReason::kPlanSteps;
    h.tick(10, &done, 1);
    assert(h.machine.stage() == ModeStage::kWalkRelease);
    h.event(ServiceEventType::kReleased, h.request(ServiceOp::kRelease).token);
    assert(h.machine.mode() == RobotMode::kEmotion && h.has(ModeActionType::kBeginLegs));
}

void cancelTransition() {
    for (const auto stage : {ModeStage::kBusy, ModeStage::kNfc, ModeStage::kWalkLevel,
                             ModeStage::kWalkCheck, ModeStage::kPose, ModeStage::kStart}) {
        Harness h;
        h.boot();
        h.facts.character_busy = stage == ModeStage::kBusy;
        h.machine.requestWalk({3});
        h.tick();
        ServiceRequest in_flight;
        if (stage == ModeStage::kWalkLevel || stage == ModeStage::kWalkCheck) {
            h.ackNfc();
            h.beginLevel();
            if (stage == ModeStage::kWalkCheck) h.finishLevel();
        } else if (stage == ModeStage::kPose || stage == ModeStage::kStart) {
            h.settle();
            in_flight = h.request(ServiceOp::kCheckPose);
            if (stage == ModeStage::kStart) {
                h.event(ServiceEventType::kPoseChecked, in_flight.token);
                in_flight = h.request(ServiceOp::kWalk);
            }
        }
        assert(h.machine.stage() == stage);
        h.machine.requestStopWalk();
        if (stage == ModeStage::kBusy || stage == ModeStage::kNfc ||
            stage == ModeStage::kWalkLevel || stage == ModeStage::kWalkCheck) {
            h.tick();
            if (stage == ModeStage::kWalkLevel)
                assert(h.request(ServiceOp::kCancelCalibration).token == h.calibrate_token);
            assert(h.machine.mode() == RobotMode::kEmotion && h.machine.owner() == BusOwner::kEmotion);
            assert(h.has(ModeActionType::kRejected) && h.has(ModeActionType::kResumeNfc));
        } else if (stage == ModeStage::kPose) {
            h.event(ServiceEventType::kPoseChecked, in_flight.token);
            assert(h.machine.stage() == ModeStage::kCancelRelease);
            assert(h.machine.owner() == BusOwner::kService);
            h.event(ServiceEventType::kReleased, h.request(ServiceOp::kRelease).token);
            assert(h.machine.mode() == RobotMode::kEmotion && h.has(ModeActionType::kBeginLegs));
        } else {
            h.event(ServiceEventType::kWalkStarted, in_flight.token);
            assert(h.machine.mode() == RobotMode::kWalk && h.request(ServiceOp::kStopWalk).token == 0);
        }
    }
}

void walkWatchdog() {
    Harness bounded;
    bounded.boot();
    const WalkPlan plan{3, -1.0f, 1234};
    bounded.walk(&plan);
    const auto limit = plan.max_ms + bounded.config.walk_stop_timeout_ms + bounded.config.walk_watchdog_margin_ms;
    bounded.tick(limit - 1);
    assert(bounded.machine.mode() == RobotMode::kWalk);
    bounded.tick(1);
    assert(bounded.machine.mode() == RobotMode::kEStop && bounded.machine.cause() == StopCause::kProtocol);
    bounded.request(ServiceOp::kStop);

    Harness unlimited;
    unlimited.boot();
    unlimited.walk();
    unlimited.tick(limit * 3);
    assert(unlimited.machine.mode() == RobotMode::kWalk);

    Harness emergency;
    emergency.boot();
    emergency.machine.requestWalk(plan);
    emergency.machine.requestStopWalk();
    emergency.key(ConsoleRequest::kEStop);
    assert(emergency.machine.mode() == RobotMode::kEStop && emergency.machine.cause() == StopCause::kConsole);
    assert(!emergency.has(ModeActionType::kSuspendNfc));
}

void hugWalkUsesNormalHandoff() {
    const WalkPlan plan{12, 15.0f};
    Harness h;
    h.boot();
    h.walk(&plan, WalkArmStyle::kHug);
    assert(h.machine.walkArmStyle() == WalkArmStyle::kHug);
    h.event(ServiceEventType::kWalkFinished);
    h.event(ServiceEventType::kReleased, h.request(ServiceOp::kRelease).token);
    assert(h.machine.mode() == RobotMode::kEmotion && h.machine.walkArmStyle() == WalkArmStyle::kSwing);
}

void autoRecovery() {
    for (const auto cause : {StopCause::kTilt, StopCause::kServo, StopCause::kImu, StopCause::kBoot}) {
        Harness h;
        h.boot();
        h.facts.imu.pitch_deg = 80;
        h.stopped(cause);
        h.tick(h.config.auto_recover_wait_ms);
        assert(h.machine.mode() == RobotMode::kEStop);
        h.facts.imu.pitch_deg = 30;
        h.facts.imu.gyro_dps = 50;
        h.tick();
        h.tick(h.config.auto_recover_hold_ms - 1);
        assert(h.machine.mode() == RobotMode::kEStop);
        h.tick(1);
        h.finishRecovery();
    }

    Harness boot;
    boot.event(ServiceEventType::kBootDone, 0, false);
    assert(boot.machine.cause() == StopCause::kBoot);
    boot.acknowledgeStop();
    boot.beginRecovery();
    boot.finishRecovery();

    Harness boot_timeout;
    boot_timeout.tick();
    boot_timeout.tick(boot_timeout.config.boot_timeout_ms);
    assert(boot_timeout.machine.cause() == StopCause::kBoot);
    boot_timeout.acknowledgeStop();
    boot_timeout.beginRecovery();
}

void manualRecovery() {
    for (const auto cause : {StopCause::kConsole, StopCause::kHeartbeat, StopCause::kProtocol}) {
        Harness h;
        h.boot();
        h.stopped(cause);
        h.event(ServiceEventType::kEStop, 0, false, StopCause::kTilt);
        h.facts.imu.roll_deg = 30;
        h.facts.imu.gyro_dps = 50;
        h.facts.imu.valid = false;
        h.tick(h.config.auto_recover_wait_ms);
        h.key(ConsoleRequest::kRecover);
        assert(h.has(ModeActionType::kRejected));
        h.facts.imu.valid = true;
        h.tick(h.config.auto_recover_hold_ms);
        h.key(ConsoleRequest::kRecover);
        assert(h.machine.mode() == RobotMode::kEStop);
        h.facts.imu.pitch_deg = 80;
        h.tick(h.config.auto_recover_hold_ms);
        h.facts.imu.pitch_deg = 30;
        h.tick();
        h.tick(h.config.auto_recover_hold_ms);
        h.finishRecovery();
    }

    Harness h;
    h.boot();
    h.stopped(StopCause::kTilt);
    h.event(ServiceEventType::kEStop, 0, false, StopCause::kServo);
    assert(h.machine.cause() == StopCause::kTilt);
    h.event(ServiceEventType::kEStop, 0, false, StopCause::kConsole);
    assert(h.machine.cause() == StopCause::kConsole);
    h.tick(h.config.auto_recover_wait_ms * 2);
    assert(h.machine.mode() == RobotMode::kEStop);
    h.key(ConsoleRequest::kRecover);
    h.finishRecovery();
}

void recoveryLimit() {
    Harness h;
    h.boot();
    h.stopped(StopCause::kServo);
    for (unsigned attempt = 1; attempt <= h.config.auto_recover_max_failures; ++attempt) {
        h.beginRecovery();
        if (attempt == 1) {
            h.event(ServiceEventType::kRecoveryDone, h.request(ServiceOp::kRecover).token, false);
            assert(h.machine.cause() == StopCause::kBoot);
            h.acknowledgeStop();
        } else if (attempt == 2) {
            h.event(ServiceEventType::kRecoveryDone, h.request(ServiceOp::kRecover).token);
            h.event(ServiceEventType::kEStop, 0, true, StopCause::kImu);
        } else {
            h.event(ServiceEventType::kRecoveryDone, h.request(ServiceOp::kRecover).token);
            h.tick(h.config.recovery_settle_ms);
            h.event(ServiceEventType::kEStop, 0, true, StopCause::kServo);
            assert(h.has(ModeActionType::kRecoveryExhausted));
        }
        assert(h.machine.mode() == RobotMode::kEStop);
    }
    h.tick(h.config.auto_recover_wait_ms * 2);
    assert(h.machine.mode() == RobotMode::kEStop);
    h.key(ConsoleRequest::kRecover);
    h.finishRecovery();

    h.stopped(StopCause::kTilt);
    for (unsigned i = 1; i < h.config.auto_recover_max_failures; ++i) {
        h.beginRecovery();
        h.tick(h.config.stand_timeout_ms);
        assert(!h.has(ModeActionType::kRecoveryExhausted));
        h.acknowledgeStop();
    }
    h.beginRecovery();
    h.finishRecovery();
    h.stopped(StopCause::kServo);
    for (unsigned i = 1; i < h.config.auto_recover_max_failures; ++i) {
        h.beginRecovery();
        h.event(ServiceEventType::kEStop, 0, true, StopCause::kServo);
        assert(!h.has(ModeActionType::kRecoveryExhausted));
    }
    h.beginRecovery();
}

void walksAlwaysRecalibrate() {
    Harness h;
    h.facts.imu.mapping_checked = false;
    h.boot();
    for (int i = 1; i <= 2; ++i) {
        h.walk();
        assert(h.calibrations == i);
        h.event(ServiceEventType::kWalkFinished);
        h.event(ServiceEventType::kReleased, h.request(ServiceOp::kRelease).token);
    }
}

void walkLevelChecks() {
    {
        Harness h;
        h.boot();
        h.key(ConsoleRequest::kWalk);
        h.ackNfc();
        for (unsigned i = 1; i <= h.config.walk_level_timeout_ms / 10; ++i) {
            h.facts.imu.roll_deg = i % 2 ? 1.0f : 0.0f;
            h.tick();
        }
        assert(!h.saw_calibrate && h.machine.acceptsEmotions());
        assert(h.has(ModeActionType::kWalkPreLevelFailed) && h.has(ModeActionType::kRejected));
    }
    {
        Harness h;
        h.boot();
        h.key(ConsoleRequest::kWalk);
        h.facts.imu.gyro_dps = 4; // Constant bias does not prevent L.
        h.ackNfc();
        h.beginLevel();
        h.finishLevel(false);
        const auto first = h.calibrate_token;
        h.beginLevel();
        assert(h.calibrate_token != first && !h.saw_confirm);
        h.facts.imu.gyro_dps = 0;
        h.finishLevel();
        h.tick(h.config.check_window_ms / 2);
        ++h.facts.imu.failure_count;
        h.tick();
        h.tick(h.config.check_window_ms / 2);
        const auto check = h.request(ServiceOp::kConfirmMapping);
        h.facts.imu.mapping_checked = true;
        h.event(ServiceEventType::kImuChecked, first);
        assert(h.machine.stage() == ModeStage::kWalkCheck);
        h.event(ServiceEventType::kImuChecked, check.token);
        assert(h.machine.stage() == ModeStage::kPose);
    }
    {
        Harness h;
        h.boot();
        h.key(ConsoleRequest::kWalk);
        h.ackNfc();
        h.beginLevel();
        h.finishLevel();
        h.tick(h.config.check_window_ms / 2);
        h.facts.imu.failure_count += h.config.check_max_misses + 1;
        h.tick();
        h.tick(h.config.check_window_ms / 2);
        assert(!h.saw_confirm);
        h.facts.imu.gyro_dps = 5;
        h.tick(h.config.walk_level_timeout_ms - 2500 + 10);
        assert(h.machine.acceptsEmotions() && h.has(ModeActionType::kWalkPreLevelFailed));
    }
    {
        Harness h;
        h.boot();
        h.key(ConsoleRequest::kWalk);
        h.ackNfc();
        h.beginLevel();
        h.key(ConsoleRequest::kStopWalk);
        assert(h.machine.acceptsEmotions() && h.has(ModeActionType::kRejected));
        assert(h.request(ServiceOp::kCancelCalibration).token == h.calibrate_token);
        h.event(ServiceEventType::kImuCalibrated, h.calibrate_token);
        assert(h.machine.acceptsEmotions() && !h.has(ModeActionType::kWalkLevelDone));
    }
}

int main() {
    hugWalkUsesNormalHandoff();
    plannedWalk();
    cancelTransition();
    walkWatchdog();
    autoRecovery();
    manualRecovery();
    recoveryLimit();
    walksAlwaysRecalibrate();
    walkLevelChecks();
    { // Initialization may fail before the first ready sample is published.
      Harness h; h.boot(false); h.walk();
      h.event(ServiceEventType::kWalkFinished);
      h.event(ServiceEventType::kReleased,h.request(ServiceOp::kRelease).token);
      assert(h.has(ModeActionType::kBeginLegs) && h.machine.acceptsEmotions()); }
    { Harness h; h.boot(); h.facts.character_busy=h.facts.legs_playing=true; h.key(ConsoleRequest::kWalk);
      assert(h.machine.stage()==ModeStage::kBusy && h.machine.updatesCharacter());
      h.tick(h.config.busy_timeout_ms); assert(h.machine.acceptsEmotions()); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.tick(h.config.nfc_ack_timeout_ms);
      assert(h.machine.acceptsEmotions() && h.has(ModeActionType::kResumeNfc)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.settle();
      const auto r=h.request(ServiceOp::kCheckPose); h.event(ServiceEventType::kPoseChecked,r.token,false);
      const auto release=h.request(ServiceOp::kRelease); assert(h.machine.owner()==BusOwner::kService);
      h.event(ServiceEventType::kReleased,r.token); assert(h.machine.owner()==BusOwner::kService);
      h.event(ServiceEventType::kReleased,release.token); assert(h.machine.acceptsEmotions());
      assert(h.has(ModeActionType::kBeginLegs)); }
    { Harness h; h.boot(); h.tick(101,nullptr,0,false); assert(h.machine.cause()==StopCause::kHeartbeat); }
    { Harness h; h.boot(); h.facts.legs_ready=false; h.tick(); assert(h.machine.cause()==StopCause::kServo); }
    { Harness h; h.boot(); h.facts.imu.valid=false; h.tick(); h.tick(199);
      assert(h.machine.acceptsEmotions()); h.tick(1); assert(h.machine.cause()==StopCause::kImu); }
    { Harness h; h.boot(); h.walk(); h.event(ServiceEventType::kEStop,0,true,StopCause::kTilt);
      assert(h.machine.owner()==BusOwner::kNone && h.has(ModeActionType::kStopLegs)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.settle();
      h.event(ServiceEventType::kEStop,0,true,StopCause::kConsole); assert(h.machine.owner()==BusOwner::kNone); }
    { Harness h; h.boot(); h.walk(); h.facts.emotion_arrived=true; h.tick(); assert(h.has(ModeActionType::kDropCommand)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.settle();
      h.tick(h.config.bus_ack_timeout_ms); assert(h.machine.mode()==RobotMode::kEStop && !h.machine.updatesCharacter()); }
    { Harness h; h.boot(); ServiceEvent batch[2]; batch[0].type=ServiceEventType::kConsole; batch[0].console=ConsoleRequest::kWalk;
      batch[1].type=ServiceEventType::kConsole; batch[1].console=ConsoleRequest::kEStop; h.tick(10,batch,2);
      assert(h.machine.mode()==RobotMode::kEStop && h.machine.cause()==StopCause::kConsole); }
    std::puts("RobotModeMachine: boot, handoff, cancellation, faults, recovery and walk-level passed");
}
