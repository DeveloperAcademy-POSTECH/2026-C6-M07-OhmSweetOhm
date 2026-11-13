#include "locomotion/RobotModeMachine.h"
#include <cassert>
#include <cstdio>
using namespace tilt::locomotion;
struct Harness {
    ModeConfig config;
    RobotModeMachine machine{config};
    ModeFacts facts;
    ModeActions actions;
    Harness() { facts.imu = {true, true, false, true, 0, 0, 0, 1, 0}; }
    void tick(unsigned ms = 10, const ServiceEvent* events = nullptr, std::size_t n = 0, bool beat = true) {
        facts.now_ms += ms; facts.imu.sample_ms = facts.now_ms; if (beat) ++facts.heartbeat;
        actions = machine.update(facts, events, n);
        for (std::size_t i=0; i<actions.size; ++i) {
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
        tick(2520); const auto r = request(ServiceOp::kRelease);
        event(ServiceEventType::kReleased,r.token);
        assert(machine.mode()==RobotMode::kEmotion && machine.owner()==BusOwner::kEmotion);
        assert(has(ModeActionType::kBeginLegs)); tick();
    }
    void walk(const WalkPlan* plan = nullptr, WalkArmStyle arms = WalkArmStyle::kSwing) {
        if (plan) { machine.requestWalk(*plan, arms); tick(); }
        else key(ConsoleRequest::kWalk);
        assert(machine.stage()==ModeStage::kNfc);
        assert(has(ModeActionType::kRestoreUpper) && has(ModeActionType::kSuspendNfc));
        facts.nfc_suspended=true; tick(); auto r=request(ServiceOp::kCheckPose);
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
            h.facts.nfc_suspended = true;
            h.tick();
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
      Harness failed; failed.event(ServiceEventType::kBootDone); failed.tick(2520);
      auto release=failed.request(ServiceOp::kRelease); failed.event(ServiceEventType::kReleased,release.token);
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
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.facts.nfc_suspended=true; h.tick();
      const auto r=h.request(ServiceOp::kCheckPose); h.event(ServiceEventType::kPoseChecked,r.token,false);
      const auto release=h.request(ServiceOp::kRelease); assert(h.machine.owner()==BusOwner::kService);
      h.event(ServiceEventType::kReleased,r.token); assert(h.machine.owner()==BusOwner::kService); // stale reply
      h.event(ServiceEventType::kReleased,release.token); assert(h.machine.mode()==RobotMode::kEmotion);
      assert(h.has(ModeActionType::kBeginLegs)); }
    { Harness h; h.boot(); h.stopped(StopCause::kConsole); h.tick(2100); h.tick(2100);
      assert(h.machine.mode()==RobotMode::kEStop); h.key(ConsoleRequest::kRecover);
      const auto r=h.request(ServiceOp::kRecover); h.event(ServiceEventType::kRecoveryDone,r.token);
      h.tick(2520); auto release=h.request(ServiceOp::kRelease); h.event(ServiceEventType::kReleased,release.token);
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
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.facts.nfc_suspended=true; h.tick();
      h.event(ServiceEventType::kEStop,0,true,StopCause::kConsole); assert(h.machine.owner()==BusOwner::kNone); }
    { Harness h; h.boot(); h.walk(); h.facts.emotion_arrived=true; h.tick(); assert(h.has(ModeActionType::kDropCommand)); }
    { Harness h; h.boot(); h.key(ConsoleRequest::kWalk); h.facts.nfc_suspended=true; h.tick();
      h.tick(h.config.bus_ack_timeout_ms); assert(h.machine.mode()==RobotMode::kEStop && !h.machine.updatesCharacter()); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      bool confirmed=false;
      for (int i=0; i<253; ++i) { h.tick(); for (std::size_t j=0;j<h.actions.size;++j)
          confirmed |= h.actions.items[j].type==ModeActionType::kService && h.actions.items[j].request.op==ServiceOp::kConfirmMapping; }
      assert(confirmed); }
    { Harness h; h.boot(); h.stopped(StopCause::kConsole); h.facts.imu.gyro_dps=4; h.key(ConsoleRequest::kRecover);
      assert(h.machine.mode()==RobotMode::kEStop && h.has(ModeActionType::kRejected)); }
    { Harness h; h.boot(); ServiceEvent batch[2]; batch[0].type=ServiceEventType::kConsole; batch[0].console=ConsoleRequest::kWalk;
      batch[1].type=ServiceEventType::kConsole; batch[1].console=ConsoleRequest::kEStop; h.tick(10,batch,2);
      assert(h.machine.mode()==RobotMode::kEStop && h.machine.cause()==StopCause::kConsole); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      for (int i=0;i<200;++i) h.tick();
      // Isolated read failures inside the window are tolerated (shared I2C with NFC).
      ++h.facts.imu.failure_count;
      bool confirmed=false;
      for (int i=0;i<52;++i) { h.tick(); for (std::size_t j=0;j<h.actions.size;++j)
          confirmed |= h.actions.items[j].type==ModeActionType::kService && h.actions.items[j].request.op==ServiceOp::kConfirmMapping; }
      assert(confirmed); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      for (int i=0;i<200;++i) h.tick();
      // A burst of read failures beyond check_max_misses restarts the window.
      h.facts.imu.failure_count += h.config.check_max_misses + 1;
      bool confirmed=false;
      for (int i=0;i<52;++i) { h.tick(); for (std::size_t j=0;j<h.actions.size;++j)
          confirmed |= h.actions.items[j].type==ModeActionType::kService && h.actions.items[j].request.op==ServiceOp::kConfirmMapping; }
      assert(!confirmed); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false;
      // Shaken for 4 s after standing: BOOT keeps retrying instead of giving up at 2.5 s.
      h.facts.imu.gyro_dps=5;
      for (int i=0;i<400;++i) { h.tick(); assert(h.machine.mode()==RobotMode::kBoot && !h.has(ModeActionType::kImuCheckFailed)); }
      h.facts.imu.gyro_dps=0;
      bool confirmed=false;
      for (int i=0;i<110 && !confirmed;++i) { h.tick(); for (std::size_t j=0;j<h.actions.size;++j)
          if (h.actions.items[j].type==ModeActionType::kService && h.actions.items[j].request.op==ServiceOp::kConfirmMapping) confirmed=true; }
      assert(confirmed && h.machine.stage()==ModeStage::kBootSettle);
      // Released to EMOTION as soon as the confirmation lands, without waiting for the timeout.
      h.facts.imu.mapping_checked=true; h.event(ServiceEventType::kImuChecked);
      const auto r=h.request(ServiceOp::kRelease); assert(!h.has(ModeActionType::kImuCheckFailed));
      h.event(ServiceEventType::kReleased,r.token); assert(h.machine.mode()==RobotMode::kEmotion); }
    { Harness h; h.event(ServiceEventType::kBootDone); h.facts.imu.mapping_checked=false; h.facts.imu.gyro_dps=5;
      // Never still: give up after settle + boot_check_timeout, report it, and still reach EMOTION.
      bool failed=false;
      for (unsigned t=0; t < h.config.settle_ms + h.config.boot_check_timeout_ms + 20 && !failed; t+=10) {
          h.tick(); failed = h.has(ModeActionType::kImuCheckFailed); }
      assert(failed && h.machine.mode()==RobotMode::kBoot);
      const auto r=h.request(ServiceOp::kRelease); h.event(ServiceEventType::kReleased,r.token);
      assert(h.machine.mode()==RobotMode::kEmotion); }
    std::puts("RobotModeMachine: boot, handoff, cancellation, faults and recovery passed");
}
