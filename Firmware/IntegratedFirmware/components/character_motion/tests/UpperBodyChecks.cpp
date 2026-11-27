#include <cassert>
#include <array>
#include <cstdio>
#include "driver/ledc.h"
#include "arm/ArmController.h"
#include "arm/WalkArmController.h"
#include "ear/EarController.h"
#include "head_pitch/HeadPitchController.h"
std::array<bool,8> enabled{};
std::array<std::uint32_t,8> duties{};
std::int64_t timeUs=1000;
unsigned channels=0, writes=0;
bool pwmWriteFails = false;
std::int64_t esp_timer_get_time() { return timeUs; }
int ledc_timer_config(const ledc_timer_config_t*) { return 0; }
int ledc_channel_config(const ledc_channel_config_t* c) { assert(c->channel<8); ++channels; return 0; }
int ledc_set_duty(int,int channel,std::uint32_t duty) {
    if (pwmWriteFails) return -1;
    ++writes; duties[channel]=duty; return 0;
}
// Models IDF 6.1 ledc_update_duty's explicit sig_out_en=true.
int ledc_update_duty(int,int channel) { enabled[channel]=true; return 0; }
int ledc_stop(int,int channel,unsigned) { enabled[channel]=false; return 0; }
void checkWalkArms(ArmController& arms) {
    const auto expectOutput = [&](ArmPose pose) {
        const auto measured = duties;
        arms.driveExternal(pose, 0);
        assert(measured == duties);
    };

    arms.play(Emotion::Surprised, 0);
    assert(arms.isPlaying());
    arms.driveExternal(ArmPoses::Neutral, 0);
    assert(!arms.isPlaying());
    auto before = writes;
    arms.update(100);
    assert(writes == before);

    WalkArmController walk(arms);
    using Phase = WalkArmController::Phase;
    unsigned long now = 100;
    walk.start(now);
    walk.update(true, false, true, Phase::kStill, now += 10);
    expectOutput(ArmPoses::Neutral);
    walk.update(true, false, true, Phase::kStepping, now += 5);
    expectOutput(ArmPoses::Neutral);
    walk.update(true, false, true, Phase::kStepping, now += 5);
    expectOutput({1, 1, 0, 0});
    // At 10 ms the 1.2-degree allowance permits at most one whole degree per joint.
    for (std::uint8_t angle = 2; angle <= 25; ++angle) {
        walk.update(true, false, true, Phase::kStepping, now += 10);
        expectOutput({angle, std::min<std::uint8_t>(angle, 10), 0, 0});
    }
    walk.update(true, false, false, Phase::kDsp, now += 250);
    expectOutput({0, 0, 25, 10});
    walk.update(true, true, false, Phase::kDsp, now += 10);
    expectOutput({0, 0, 24, 9});
    walk.update(true, true, true, Phase::kStepping, now += 250);
    expectOutput(ArmPoses::Neutral);

    walk.start(now);
    walk.update(true, false, true, Phase::kStepping, now += 250);
    expectOutput({25, 10, 0, 0});
    walk.update(false, false, true, Phase::kStepping, now += 250);
    expectOutput(ArmPoses::Neutral);
    walk.update(true, false, true, Phase::kStepping, now += 250);
    walk.finish(now);
    expectOutput(ArmPoses::Neutral);

    constexpr ArmPose hug{120, 20, 120, 20};
    before = writes;
    walk.updateFixedPose(hug, false, now += 500);
    assert(writes == before);
    walk.updateFixedPose(hug, true, now += 10);
    expectOutput({1, 1, 1, 1});
    for (int i = 1; i < 119; ++i) assert(!walk.moveToward(hug, now += 10));
    expectOutput({119, 20, 119, 20});
    pwmWriteFails = true;
    assert(!walk.moveToward(hug, now += 10));
    pwmWriteFails = false;
    assert(walk.moveToward(hug, now += 10));
    expectOutput(hug);
    walk.finish(now);
    expectOutput(ArmPoses::Neutral);
}

void checkHeadPitch(HeadPitchController& head, unsigned channel) {
    auto dutyForOffset = [](int offset) {
        const int angle = AppConfig::HEAD_PITCH_CENTER_ANGLE + offset;
        const unsigned pulse = AppConfig::HEAD_PITCH_SERVO_MIN_US +
            ((AppConfig::HEAD_PITCH_SERVO_MAX_US - AppConfig::HEAD_PITCH_SERVO_MIN_US) * angle + 90) / 180;
        return (pulse * (1u << 14) + 10000) / 20000;
    };
    head.playNodding(timeUs / 1000);
    assert(head.isPlaying());
    const auto before = writes;
    head.driveExternal(-20);
    assert(!head.isPlaying() && writes == before + 1);
    assert(duties[channel] == dutyForOffset(-10));
    head.update(timeUs / 1000 + 1000);
    assert(writes == before + 1);

    head.release();
    assert(!enabled[channel]);
    const auto channel_count = channels;
    head.driveExternal(20);
    assert(enabled[channel] && channels == channel_count);
    assert(duties[channel] == dutyForOffset(11));
    head.restoreNeutral();
    assert(duties[channel] == dutyForOffset(0) && !head.isPlaying());
}

int main() {
    ServoOutput ls,la,rs,ra;
    ls.attach(AppConfig::LEFT_SHOULDER_PIN,500,2400);
    EarController ears; ArmController arms; HeadPitchController head;
    ears.begin(); arms.begin(ls,la,rs,ra); head.begin();
    assert(channels==4 && !la.attached()); // untouched lazy arm attachment
    checkHeadPitch(head, channels - 1);
    arms.release(); ears.release(); head.release();
    for(bool on:enabled) assert(!on);
    for(int i=0;i<32;++i) {
        ears.restoreNeutral(); arms.restoreNeutral(); head.restoreNeutral();
        assert(channels==7 && !ls.released() && !la.released() && !rs.released() && !ra.released());
        assert(!ears.isPlaying() && !arms.isPlaying() && !head.isPlaying());
        for(unsigned j=0;j<channels;++j) assert(enabled[j]);
        ears.release(); arms.release(); head.release();
        for(bool on:enabled) assert(!on);
    }
    ears.restoreNeutral(); ears.setIdleEnabled(false);
    auto before=writes; timeUs+=100000000; ears.update(timeUs/1000); assert(writes==before);
    ears.setIdleEnabled(true); ears.update(timeUs/1000); assert(writes>before);
    head.restoreNeutral(); head.playNodding(timeUs/1000); assert(head.isPlaying());
    for(int i=0;i<300;++i) { timeUs+=10000; head.update(timeUs/1000); }
    assert(!head.isPlaying());
    // Hold phases remain busy until every keyframe has completed.
    ears.play(Emotion::Surprised,timeUs/1000); arms.play(Emotion::Surprised,timeUs/1000);
    assert(ears.isPlaying());
    for(int i=0;i<2000;++i) { timeUs+=10000; ears.update(timeUs/1000); arms.update(timeUs/1000); }
    assert(!ears.isPlaying() && !arms.isPlaying());
    checkWalkArms(arms);
    std::puts("Upper body: 32 PWM release/restore cycles, lazy attach, idle and busy passed");
}
