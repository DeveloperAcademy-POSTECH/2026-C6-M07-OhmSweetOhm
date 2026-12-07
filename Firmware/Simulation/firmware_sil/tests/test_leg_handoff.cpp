#include "bridge/sil_api.h"
#include "leg/LegController.h"
#include "leg_actuator/Sts3215Bus.h"
#include "config/SafetyConfig.h"
#include <cassert>
#include <cmath>
#include <cstdio>

namespace {
double q[8], qd[8]{};
void stand(double knee_error_deg = 0) {
    sil_stand_angles(q); q[2] += knee_error_deg * tilt::DEG2RAD;
    sil_set_legs(q, qd);
}
float command(int joint) {
    if (!tilt::jointPresent(joint)) return tilt::ABSENT_JOINT_RAD;
    const auto id = tilt::SERVO_ID[joint];
    const auto ticks = sil_servo_register(id, 42) | (sil_servo_register(id, 43) << 8);
    return tilt::pose::tickToRad(joint, ticks);
}
}
int main() {
    assert(sil_init("{\"time_scale\":1}") == ESP_OK);
    tilt::sts3215::Sts3215Bus owner;
    assert(owner.initialize() == ESP_OK);
    LegController legs;
    stand(4); assert(!legs.begin() && !legs.isReady());
    assert(!legs.play(Emotion::Surprised, 100));
    // Failed initialization must not delete the service-owned UART driver.
    assert(owner.ping(tilt::ACTIVE_SERVO_ID[0]) == ESP_OK);
    stand(); assert(legs.begin() && legs.isReady());
    // A previously ready controller must replace its cached pose at handoff.
    stand(1.5); assert(legs.begin());
    assert(legs.play(Emotion::Surprised, 100));
    legs.update(100);
    assert(std::fabs(command(2) - q[2]) < tilt::RAD_PER_TICK);
    assert(!legs.begin() && legs.isPlaying()); // Never interrupt a live motion.
    legs.stop();
    stand(2.5); assert(legs.begin());
    assert(legs.play(Emotion::Disappointed, 100)); // Previously rejected at 35deg/s.
    float previous[8]; unsigned completed = 0;
    for (unsigned elapsed = 0; elapsed <= 5000; elapsed += 10) {
        legs.update(100 + elapsed);
        for (int j = 0; j < 8; ++j) {
            const auto value = command(j);
            if (elapsed) {
                const auto speed = std::fabs(value - previous[j]) / .01f;
                // Quantization error is at most one tick at either endpoint.
                assert(speed <= tilt::config::safety::kMaximumJointVelocityRadiansPerSecond[j] + 2 * tilt::RAD_PER_TICK / .01f);
            }
            previous[j] = value;
        }
        if (!legs.isPlaying()) { completed = elapsed; break; }
    }
    assert(completed > 4600 && completed < 4700);
    for (int j = 0; j < 8; ++j) assert(std::fabs(command(j) - LegPoses::Neutral[j]) < tilt::RAD_PER_TICK);
    // Revalidation must disable motion on an unsafe pose, even if already ready.
    stand(4); assert(!legs.begin() && !legs.isReady());
    assert(!legs.play(Emotion::Disappointed, 100));
    assert(owner.ping(tilt::ACTIVE_SERVO_ID[0]) == ESP_OK);
    stand(); q[0] = 30 * tilt::DEG2RAD; sil_set_legs(q, qd);
    assert(legs.begin() == tilt::HIP_ROLL_FIXED && legs.isReady() == tilt::HIP_ROLL_FIXED);
    stand(); assert(legs.begin());
    assert(legs.play(CharacterAction::Dance, 100));
    for (unsigned elapsed = 0; elapsed <= 9000; elapsed += 10) legs.update(100 + elapsed);
    assert(!legs.isPlaying() && legs.isReady());
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        assert(std::fabs(command(j) - LegPoses::Neutral[j]) < tilt::RAD_PER_TICK);
    legs.emergencyStop();
    sil_stats_t stats{}; sil_stats(&stats); assert(stats.bus_violations == 0 && stats.absent_id_packets == 0);
    sil_stop();
    std::puts("Leg handoff: retry, measured pose, active-motion guard, safe retiming and range rejection passed");
}
