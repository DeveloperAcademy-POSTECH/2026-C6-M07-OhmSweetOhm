#include <cassert>
#include <cmath>
#include "gait/SagittalBalance.h"

using namespace tilt::locomotion;

int main() {
    SagittalBalance balance;
    SagittalBalanceParams params;
    auto out = balance.update(params, -10, -100, .01f, 0, Phase::kPush, Leg::kLeft, 60, 0);
    assert(out.ankle_deg[0] == 0 && out.ankle_deg[1] == 0);

    params.angle_enabled = true;
    params.swing_level_enabled = true;
    balance.reset(-30);
    out = balance.update(params, -30, 0, .01f, 10, Phase::kLand, Leg::kLeft, 60, 0);
    assert(out.stance_deg == -6 && out.swing_deg == 6);
    assert(out.ankle_deg[0] == -2 && out.ankle_deg[1] == 2);
    params.slew_deg_s = 10000;
    out = balance.update(params, -30, 0, .01f, 20, Phase::kDsp, Leg::kLeft, 60, 0);
    assert(out.ankle_deg[0] == -6 && out.ankle_deg[1] == 6);
    out = balance.update(params, -30, 0, .01f, 50, Phase::kPush, Leg::kRight, 60, 0);
    assert(out.ankle_deg[0] == -6 && out.ankle_deg[1] == 0);
    out = balance.update(params, -30, 0, .01f, 80, Phase::kPush, Leg::kRight, 60, 0);
    assert(out.ankle_deg[0] == -6 && out.ankle_deg[1] == -6);
    params.slew_deg_s = 200;
    out = balance.update(params, -30, 0, .01f, 90, Phase::kStopped, Leg::kRight, 60, 0);
    assert(out.ankle_deg[0] == -4 && out.ankle_deg[1] == -4);

    params = {};
    params.damp_enabled = true;
    balance.reset(0);
    out = balance.update(params, 0, -100, .01f, 0, Phase::kSettle, Leg::kLeft, 60, 0);
    assert(out.gyro_y_f > -100 && out.gyro_y_f < 0 && out.stance_deg < 0);
    params.damp_enabled = false;
    params.lean_deg = 2;
    balance.reset(0);
    out = balance.update(params, 0, 0, .01f, 0, Phase::kSettle, Leg::kLeft, 60, 2);
    assert(out.ankle_deg[0] == -2 && out.ankle_deg[1] == -2);
}
