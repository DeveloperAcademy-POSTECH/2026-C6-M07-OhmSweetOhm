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
    // One main tick; answers an automatic level calibration request like the service would.
    void autoTick(bool calibration_ok = true) {
        const int before = calibrations; tick();
        if (calibrations != before) { ServiceEvent e{ServiceEventType::kImuCalibrated, calibrate_token, calibration_ok}; tick(10,&e,1); }
    }
    ServiceRequest untilRelease() {
        for (int i=0; i<2000; ++i) {
            bool released=false;
            for (std::size_t j=0;j<actions.size;++j) released |= actions.items[j].type==ModeActionType::kService && actions.items[j].request.op==ServiceOp::kRelease;
            if (released) break;
            autoTick();
        }
        return request(ServiceOp::kRelease);
    }
    // NFC acknowledged: the pose check is requested on the next tick (no extra IMU wait).
    void settle() {
        facts.nfc_suspended=true; tick();
        assert(machine.stage()==ModeStage::kPose);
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
    void boot() {
        event(ServiceEventType::kBootDone); assert(machine.stage()==ModeStage::kBootSettle);
        const auto r = untilRelease();
        event(ServiceEventType::kReleased,r.token);
        assert(machine.mode()==RobotMode::kEmotion && machine.owner()==BusOwner::kEmotion);
        assert(has(ModeActionType::kBeginLegs)); tick();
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
        const auto r=request(ServiceOp::kStop); assert(machine.owner()==BusOwner::kService);
        event(ServiceEventType::kReleased,r.token); assert(machine.owner()==BusOwner::kNone);
        assert(machine.mode()==RobotMode::kEStop);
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
    for (const auto stage : {ModeStage::kBusy, ModeStage::kNfc, ModeStage::kPose, ModeStage::kStart}) {
        Harness h;
        h.boot();
        h.facts.character_busy = stage == ModeStage::kBusy;
        h.machine.requestWalk({3});
        h.tick();
        ServiceRequest in_flight;
        if (stage == ModeStage::kPose || stage == ModeStage::kStart) {
            h.settle();
            in_flight = h.request(ServiceOp::kCheckPose);
            if (stage == ModeStage::kStart) {
                h.event(ServiceEventType::kPoseChecked, in_flight.token);
                in_flight = h.request(ServiceOp::kWalk);
            }
        }
        assert(h.machine.stage() == stage);
        h.machine.requestStopWalk();
        if (stage == ModeStage::kBusy || stage == ModeStage::kNfc) {
            h.tick();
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

int main() {
    hugWalkUsesNormalHandoff();
    plannedWalk();
    cancelTransition();
    walkWatchdog();
    { Harness h; h.boot(); h.walk(); h.event(ServiceEventType::kWalkFinished);
      const auto r=h.request(ServiceOp::kRelease); assert(h.machine.owner()==BusOwner::kService);
      h.event(ServiceEventType::kReleased,r.token); assert(h.machine.mode()==RobotMode::kEmotion);
      assert(h.has(ModeActionType::kResumeNfc) && h.has(ModeActionType::kIdleOn) && h.has(ModeActionType::kBeginLegs)); }
    { // Initialization may fail before the first ready sample is published.
      Harness failed; failed.event(ServiceEventType::kBootDone);
      auto release=failed.untilRelease(); failed.event(ServiceEventType::kReleased,release.token);
      failed.facts.legs_ready=false; failed.tick(); failed.walk();
      failed.event(ServiceEventType::kWalkFinished); release=failed.request(ServiceOp::kRelease);
      failed.event(ServiceEventType::kReleased,release.token);
      assert(failed.has(ModeActionType::kBeginLegs) && failed.machine.mode()==RobotMode::kEmotion); }
    { Harness h; h.event(ServiceEventType::kBootDone,0,false); assert(h.machine.cause()==StopCause::kBoot); }
    { Harness h; h.boot(); h.facts.imu.mapping_checked=false; h.key(ConsoleRequest::kWalk);
      assert(h.machine.mode()==RobotMode::kEmotion && h.has(ModeActionType::kRejected)); }
    { Harness h; h.boot(); h.facts.character_busy=h.facts.legs_playing=true; h.key(ConsoleRequest::kWalk);
      assert(h.machine.stage()==ModeStage::kBusy && h.machine.updatesCharacter());
      h.tick(h.config.busy_timeout_ms); assert(h.machine.mode()==RobotMode::kEmotion); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.tick(h.config.nfc_ack_timeout_ms);
      assert(h.machine.mode()==RobotMode::kEmotion && h.has(ModeActionType::kResumeNfc)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.settle();
      const auto r=h.request(ServiceOp::kCheckPose); h.event(ServiceEventType::kPoseChecked,r.token,false);
      const auto release=h.request(ServiceOp::kRelease); assert(h.machine.owner()==BusOwner::kService);
      h.event(ServiceEventType::kReleased,r.token); assert(h.machine.owner()==BusOwner::kService); // stale reply
      h.event(ServiceEventType::kReleased,release.token); assert(h.machine.mode()==RobotMode::kEmotion);
      assert(h.has(ModeActionType::kBeginLegs)); }
    { Harness h; h.boot(); h.stopped(StopCause::kConsole); h.tick(2100); h.tick(2100);
      assert(h.machine.mode()==RobotMode::kEStop); h.key(ConsoleRequest::kRecover);
      const auto r=h.request(ServiceOp::kRecover); h.event(ServiceEventType::kRecoveryDone,r.token);
      auto release=h.untilRelease(); h.event(ServiceEventType::kReleased,release.token);
      assert(h.has(ModeActionType::kBeginLegs) && h.has(ModeActionType::kRestoreUpper)); }
    { Harness h; h.boot(); h.stopped(StopCause::kTilt);
      h.facts.imu.gyro_dps=4; h.tick(2100); assert(h.machine.mode()==RobotMode::kEStop);
      h.facts.imu.gyro_dps=0; h.tick(); h.tick(1999); assert(h.machine.mode()==RobotMode::kEStop);
      h.tick(1); assert(h.machine.stage()==ModeStage::kRecovery); }
    { Harness h; h.boot(); h.stopped(StopCause::kTilt); h.event(ServiceEventType::kEStop,0,false,StopCause::kServo);
      h.tick(2100); h.tick(2100); assert(h.machine.cause()==StopCause::kServo && h.machine.mode()==RobotMode::kEStop); }
    { Harness h; h.boot(); h.tick(101,nullptr,0,false); assert(h.machine.cause()==StopCause::kHeartbeat); }
    { Harness h; h.boot(); h.facts.legs_ready=false; h.tick(); assert(h.machine.cause()==StopCause::kServo); }
    { Harness h; h.boot(); h.facts.imu.valid=false; h.tick(); h.tick(199);
      assert(h.machine.mode()==RobotMode::kEmotion); h.tick(1); assert(h.machine.cause()==StopCause::kImu); }
    { Harness h; h.boot(); h.walk(); h.event(ServiceEventType::kEStop,0,true,StopCause::kTilt);
      assert(h.machine.owner()==BusOwner::kNone && h.has(ModeActionType::kStopLegs)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.settle();
      h.event(ServiceEventType::kEStop,0,true,StopCause::kConsole); assert(h.machine.owner()==BusOwner::kNone); }
    { Harness h; h.boot(); h.walk(); h.facts.emotion_arrived=true; h.tick(); assert(h.has(ModeActionType::kDropCommand)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.settle();
      h.tick(h.config.bus_ack_timeout_ms); assert(h.machine.mode()==RobotMode::kEStop && !h.machine.updatesCharacter()); }
    { Harness h; h.boot(); h.stopped(StopCause::kConsole); h.facts.imu.gyro_dps=4; h.key(ConsoleRequest::kRecover);
      assert(h.machine.mode()==RobotMode::kEStop && h.has(ModeActionType::kRejected)); }
    { Harness h; h.boot(); ServiceEvent batch[2]; batch[0].type=ServiceEventType::kConsole; batch[0].console=ConsoleRequest::kWalk;
      batch[1].type=ServiceEventType::kConsole; batch[1].console=ConsoleRequest::kEStop; h.tick(10,batch,2);
      assert(h.machine.mode()==RobotMode::kEStop && h.machine.cause()==StopCause::kConsole); }

    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      const auto stand=h.facts.now_ms;
      // BOOT: settle, then quiet, then automatic L. No k before a fresh L.
      for (int i=0;i<400 && !h.saw_calibrate;++i) h.tick();
      assert(h.saw_calibrate && !h.saw_confirm);
      assert(h.facts.now_ms - stand >= h.config.settle_ms + h.config.level_quiet_ms);
      for (int i=0;i<50;++i) { h.tick(); assert(!h.saw_confirm && h.machine.stage()==ModeStage::kBootSettle); }
      h.event(ServiceEventType::kImuCalibrated, h.calibrate_token, true);
      for (int i=0;i<120 && !h.saw_confirm;++i) h.tick();
      assert(h.saw_confirm && h.machine.stage()==ModeStage::kBootSettle);
      // Released to EMOTION as soon as k lands.
      h.facts.imu.mapping_checked=true; h.event(ServiceEventType::kImuChecked);
      const auto r=h.request(ServiceOp::kRelease); assert(!h.has(ModeActionType::kImuCheckFailed));
      h.event(ServiceEventType::kReleased,r.token); assert(h.machine.mode()==RobotMode::kEmotion); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      // Wobbling (bias-independent variation) blocks L; stillness then starts it.
      for (int i=0;i<300;++i) { h.facts.imu.roll_deg = (i%2) ? 1.0f : 0.0f; h.tick(); }
      assert(!h.saw_calibrate);
      h.facts.imu.roll_deg=0;
      for (int i=0;i<60 && !h.saw_calibrate;++i) h.tick();
      assert(h.saw_calibrate); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false; h.facts.imu.gyro_dps=4;
      // A constant (stale-bias) rate is still "quiet": L starts anyway.
      for (int i=0;i<300 && !h.saw_calibrate;++i) h.tick();
      assert(h.saw_calibrate); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      // A rejected calibration (|g| / Z) is redone.
      for (int i=0;i<300 && !h.saw_calibrate;++i) h.tick();
      h.event(ServiceEventType::kImuCalibrated, h.calibrate_token, false);
      const int first=h.calibrations;
      for (int i=0;i<100 && h.calibrations==first;++i) h.tick();
      assert(h.calibrations==first+1 && !h.saw_confirm); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      // Calibration ok but one isolated read failure inside the k window is tolerated.
      for (int i=0;i<300 && !h.saw_calibrate;++i) h.autoTick();
      for (int i=0;i<50;++i) h.tick();
      ++h.facts.imu.failure_count;
      for (int i=0;i<70 && !h.saw_confirm;++i) h.tick();
      assert(h.saw_confirm); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      for (int i=0;i<300 && !h.saw_calibrate;++i) h.autoTick();
      for (int i=0;i<50;++i) h.tick();
      // A burst beyond check_max_misses restarts the k window.
      h.facts.imu.failure_count += h.config.check_max_misses + 1;
      for (int i=0;i<52;++i) h.tick();
      assert(!h.saw_confirm); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false; h.facts.imu.gyro_dps=5;
      // L succeeds but k never passes: L is redone, then BOOT gives up, reports it and still reaches EMOTION.
      bool failed=false;
      for (unsigned t=0; t < h.config.settle_ms + h.config.boot_check_timeout_ms + 40 && !failed; t+=10) {
          h.autoTick(); failed = h.has(ModeActionType::kImuCheckFailed); }
      assert(failed && h.calibrations >= 2 && h.machine.mode()==RobotMode::kBoot);
      const auto r=h.request(ServiceOp::kRelease); h.event(ServiceEventType::kReleased,r.token);
      assert(h.machine.mode()==RobotMode::kEmotion); }
    std::puts("RobotModeMachine: boot, handoff, cancellation, faults and recovery passed");
}
