#include <cassert>
#include <cstring>
#include <deque>
#include <functional>
#include <string>
#include "locomotion/FakeHardware.h"
#include "locomotion/LowerBodyService.h"
using namespace tilt::locomotion;
using namespace tilt::diagnostics;
struct Queue { unsigned capacity; std::size_t bytes; std::deque<std::vector<unsigned char>> items; };
QueueHandle_t xQueueCreate(unsigned n, std::size_t bytes) { return new Queue{n,bytes,{}}; }
int xQueueSend(QueueHandle_t handle, const void* data, unsigned) {
    auto& q=*static_cast<Queue*>(handle); if(q.items.size()==q.capacity) return 0;
    q.items.emplace_back(q.bytes); std::memcpy(q.items.back().data(), data,q.bytes); return 1;
}
int xQueueReceive(QueueHandle_t handle, void* data, unsigned) {
    auto& q=*static_cast<Queue*>(handle); if(q.items.empty()) return 0;
    std::memcpy(data,q.items.front().data(),q.bytes); q.items.pop_front(); return 1;
}
void vQueueDelete(QueueHandle_t h) { delete static_cast<Queue*>(h); }
void (*taskEntry)(void*); void* taskArg;
int xTaskCreatePinnedToCore(void (*fn)(void*), const char*, unsigned, void* arg, unsigned priority, TaskHandle_t* task, int core) {
    assert(priority==5 && core==1); taskEntry=fn; taskArg=arg; *task=reinterpret_cast<void*>(1); return 1;
}
struct Done {};
unsigned tickCount=0;
std::function<void()> script;
TickType_t xTaskGetTickCount() { return clock_us/10000; }
void vTaskDelayUntil(TickType_t* previous, TickType_t period) {
    clock_us += period*10000; *previous += period; ++tickCount; script();
}
std::string input;
int readInput(std::uint8_t* dst,std::size_t capacity) {
    const auto n=std::min(capacity,input.size()); std::memcpy(dst,input.data(),n); input.erase(0,n); return n;
}
bool anyUart(const std::vector<int>& events) {
    for (int event:events) if (event!=400 && event!=401) return true;
    return false;
}
int main() {
    reset();
    LowerBodyRuntime runtime;
    DiagnosticLog buffer; TaggedLog log(buffer,esp_timer_get_time);
    ModeConfig config;
    LowerBodyService service(runtime,log,config,readInput);
    const auto bus = reinterpret_cast<i2c_master_bus_t*>(1);
    assert(service.initialize(bus).error==ESP_OK && fake.imu_bus==bus);
    assert(service.start());
    bool booted=false, released=false, reacquired=false, rejected=false, stopped=false;
    bool sawNumber = false, sawRightStance = false, sawStopping = false, sawFinishing = false;
    unsigned releasedAt=0, completed=0;
    std::string walkLog;
    script=[&] {
        service.beatMain();
        // Model ideal physical tracking of the previously transmitted joint targets.
        if(fake.modern_writes) fake.ticks=fake.sent;
        const auto walk = service.walk();
        if (walk.active) {
            assert(walk.sample_ms <= static_cast<std::uint64_t>(clock_us / 1000));
            assert(walk.phase != Phase::kIdle && walk.head_pitch_deg == -3);
            if (walk.steps == 1) sawRightStance |= walk.stance == tilt::locomotion::Leg::kRight;
            sawStopping |= walk.stopping;
            sawFinishing |= walk.phase == Phase::kStopped;
            // Delay the measured stand pose across the first finishing cycle.
            if (completed == 0 && walk.stopping && walk.phase == Phase::kDsp) fake.ticks[0] += 80;
        } else {
            assert(walk.phase == Phase::kIdle && walk.head_pitch_deg == 0);
        }
        ServiceEvent e;
        while(service.poll(e)) {
            if(e.type==ServiceEventType::kBootDone) {
                assert(e.ok); booted=true;
                assert(service.send({ServiceOp::kRelease,10}));
            } else if(e.type==ServiceEventType::kReleased && e.token==10) {
                released=true; releasedAt=tickCount;
                assert(service.context(RobotMode::kEmotion,ModeStage::kStable,BusOwner::kEmotion,StopCause::kNone,true));
            } else if(e.type==ServiceEventType::kPoseChecked) {
                assert(reacquired);
                if (e.token == 11) {
                    rejected=true; assert(!e.ok); // mapping not yet confirmed
                    assert(service.send({ServiceOp::kRelease,12}));
                } else {
                    assert(e.token == 14 && e.ok);
                    assert(service.send({ServiceOp::kWalk,15,0,{3,15.0f,20000}}));
                }
            } else if(e.type==ServiceEventType::kReleased && e.token==12) {
                assert(service.context(RobotMode::kEmotion,ModeStage::kStable,BusOwner::kEmotion,StopCause::kNone,true));
                // A stop sent while passive must not affect the subsequent walk.
                assert(service.send({ServiceOp::kStopWalk}));
                assert(service.send({ServiceOp::kConfirmMapping}));
                input="ddd3";
            } else if(e.type==ServiceEventType::kConsole && e.plan.steps > 0) {
                assert(e.console == ConsoleRequest::kWalk && e.plan.steps == 3 && e.plan.stride_mm == -1.0f);
                sawNumber = true;
            } else if(e.type==ServiceEventType::kImuChecked) {
                assert(e.ok);
                assert(service.send({ServiceOp::kCheckPose,14}));
            } else if(e.type==ServiceEventType::kWalkStarted) {
                assert(e.ok && walk.active && walk.phase == Phase::kSettle && !walk.stopping);
                if (e.token == 16) {
                    assert(service.send({ServiceOp::kStopWalk}));
                    assert(service.send({ServiceOp::kStopWalk}));
                } else {
                    assert(e.token == 15);
                    input = "Dd";
                }
            } else if(e.type==ServiceEventType::kWalkFinished) {
                assert(!walk.active);
                if (completed++ == 0) {
                    assert(e.steps == 4 && e.end == WalkEndReason::kPlanSteps);
                    assert(service.send({ServiceOp::kWalk,16}));
                } else {
                    assert(e.steps == 1 && e.end == WalkEndReason::kStopRequest);
                    assert(service.send({ServiceOp::kRelease,17}));
                }
            } else if(e.type==ServiceEventType::kReleased && e.token==17) {
                input=" ";
            } else if(e.type==ServiceEventType::kEStop) {
                assert(e.cause==StopCause::kConsole && !e.ok); // main owns: no service UART
                stopped=true; assert(service.send({ServiceOp::kStop,13}));
            } else if(e.type==ServiceEventType::kReleased && e.token==13) {
                assert(stopped); throw Done{};
            }
        }
        if(released && !reacquired && tickCount>releasedAt+1) {
            assert(!anyUart(fake.events)); // UART silent across complete emotion cycles
            if(tickCount==releasedAt+6) {
                input="osw"; // o/s must NOT arm/stand, w is a mode request only
            }
            if(tickCount>releasedAt+10) { reacquired=true; assert(service.send({ServiceOp::kCheckPose,11})); }
        }
        fake.events.clear();
        DiagnosticLog::Line line;
        while(buffer.pop(line)) {
            const std::string text(line.text, line.size);
            if (text.find("plan stop:") != std::string::npos ||
                text == "exp change rejected while walking\n") walkLog += text;
        }
        if(tickCount>1800) { assert(false); throw Done{}; }
    };
    try { taskEntry(taskArg); } catch(const Done&) {}
    assert(booted && released && reacquired && rejected && stopped && failures==0);
    assert(completed == 2 && sawNumber && sawRightStance && sawStopping && sawFinishing);
    assert(walkLog == "exp change rejected while walking\nexp change rejected while walking\n"
                      "plan stop: steps=3 (target 3)\n");
    std::puts("LowerBodyService: UART handoff, E-STOP, walk plans and snapshots passed");
}
