#include <cassert>
#include <array>
#include <cstdio>
#include "driver/ledc.h"
#include "arm/ArmController.h"
#include "ear/EarController.h"
#include "head_pitch/HeadPitchController.h"
std::array<bool,8> enabled{};
std::int64_t timeUs=1000;
unsigned channels=0, writes=0;
std::int64_t esp_timer_get_time() { return timeUs; }
int ledc_timer_config(const ledc_timer_config_t*) { return 0; }
int ledc_channel_config(const ledc_channel_config_t* c) { assert(c->channel<8); ++channels; return 0; }
int ledc_set_duty(int,int,std::uint32_t) { ++writes; return 0; }
// Models IDF 6.1 ledc_update_duty's explicit sig_out_en=true.
int ledc_update_duty(int,int channel) { enabled[channel]=true; return 0; }
int ledc_stop(int,int channel,unsigned) { enabled[channel]=false; return 0; }
int main() {
    ServoOutput ls,la,rs,ra;
    ls.attach(AppConfig::LEFT_SHOULDER_PIN,500,2400);
    EarController ears; ArmController arms; HeadPitchController head;
    ears.begin(); arms.begin(ls,la,rs,ra); head.begin();
    assert(channels==4 && !la.attached()); // untouched lazy arm attachment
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
    std::puts("Upper body: 32 PWM release/restore cycles, lazy attach, idle and busy passed");
}
