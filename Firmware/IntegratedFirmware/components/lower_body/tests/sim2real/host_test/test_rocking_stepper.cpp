// Host test for the sim2real RockingStepper port.
//
// 1. Golden replay: feed the exact roll / roll-rate inputs that the MuJoCo-verified
//    Python gait (tests/tilt_rock/sim/rocking_gait.py, BAM + IMU filter) received,
//    and require the same phases, push regulation, joint targets and rate-limited
//    commands.
// 2. Sign check against the shared firmware kinematics: the planar IK used by the
//    gait must move the sole the same way in tilt::fk_foot (reversed-knee stand).
// 3. Stop / abort behaviour and joint-limit coverage.
//
// Build (from this folder):
//   g++ -std=c++17 -O1 -I../main -I../../../include test_rocking_stepper.cpp
//       ../main/RockingStepper.cpp ../../../src/kinematics/kinematics.cpp -o test_rocking_stepper
//   ./test_rocking_stepper golden_stride0.csv golden_stride15.csv

#include <cmath>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

#include "RockingStepper.h"
#include "config/tilt_config.h"
#include "kinematics/tilt_kinematics.h"

using namespace sim2real;

namespace {
int g_fail = 0;
#define CHECK(cond, ...) do { if (!(cond)) { ++g_fail; std::printf("FAIL %s:%d: ", __FILE__, __LINE__); std::printf(__VA_ARGS__); std::printf("\n"); } } while (0)

struct Row {
    std::uint32_t t_ms; double roll, rate; double tgt[8], cmd[8]; int phase, stance, steps; double push_now;
};

std::vector<Row> load(const char* path) {
    std::vector<Row> rows; std::ifstream in(path); std::string line;
    while (std::getline(in, line)) {
        if (line.empty() || line[0] == '#') continue;
        std::stringstream ss(line); std::string cell; std::vector<double> v;
        while (std::getline(ss, cell, ',')) v.push_back(std::stod(cell));
        if (v.size() != 23) { std::printf("bad row in %s (%zu cols)\n", path, v.size()); continue; }
        Row r{}; r.t_ms = static_cast<std::uint32_t>(v[0]); r.roll = v[1]; r.rate = v[2];
        for (int j = 0; j < 8; ++j) { r.tgt[j] = v[3 + j]; r.cmd[j] = v[11 + j]; }
        r.phase = static_cast<int>(v[19]); r.stance = static_cast<int>(v[20]);
        r.steps = static_cast<int>(v[21]); r.push_now = v[22];
        rows.push_back(r);
    }
    return rows;
}

void golden(const char* path, float stride) {
    const auto rows = load(path);
    CHECK(!rows.empty(), "no rows in %s", path);
    StepperParams p; p.stride_mm = stride;
    RockingStepper g(p); g.start(0, Leg::kLeft);
    double max_tgt = 0, max_cmd = 0; int phase_mismatch = 0;
    for (const auto& r : rows) {
        g.update(r.t_ms, static_cast<float>(r.roll), static_cast<float>(r.rate), std::isfinite(r.rate));
        const auto tgt = g.target();
        const auto& cmd = g.limit(0.01f);
        for (int j = 0; j < 8; ++j) {
            max_tgt = std::max(max_tgt, std::fabs(tgt[j] - r.tgt[j]));
            max_cmd = std::max(max_cmd, std::fabs(cmd[j] - r.cmd[j]));
        }
        const int phase = static_cast<int>(g.phase()) - 1;  // Python 0=SETTLE..4=DSP
        if (phase != r.phase || static_cast<int>(g.stance()) != r.stance || static_cast<int>(g.steps()) != r.steps) {
            if (phase_mismatch++ < 5)
                std::printf("  mismatch t=%u: phase %s/py %d stance %d/%d steps %u/%d\n", r.t_ms,
                            phaseName(g.phase()), r.phase, int(g.stance()), r.stance, g.steps(), r.steps);
        }
        CHECK(std::fabs(g.pushNow() - r.push_now) < 1e-3, "push_now t=%u %f vs %f", r.t_ms, g.pushNow(), r.push_now);
        int bad = -1;
        for (int j = 0; j < 8; ++j) {
            const auto& lim = tilt::jointLimit(j);
            if (cmd[j] < lim.minimum_rad || cmd[j] > lim.maximum_rad) bad = j;
        }
        CHECK(bad < 0, "joint %d outside tilt::JOINT_LIMIT at t=%u", bad, r.t_ms);
    }
    std::printf("golden %s: %zu cycles, %u steps, max |target diff| %.2e rad, max |cmd diff| %.2e rad, phase mismatches %d\n",
                path, rows.size(), g.steps(), max_tgt, max_cmd, phase_mismatch);
    CHECK(phase_mismatch == 0, "phase sequence differs from the Python reference");
    CHECK(max_tgt < 1e-4 && max_cmd < 1e-4, "joint output differs from the Python reference");
}

void signCheck() {
    // Stand pose must equal the firmware reversed stand [0, +20, -40, +20] deg.
    const auto stand = standPose();
    const float ref[4] = {0.0f, 20.0f, -40.0f, 20.0f};
    for (int j = 0; j < 8; ++j)
        CHECK(std::fabs(stand[j] - ref[j % 4] * tilt::DEG2RAD) < 1e-5f, "stand joint %d = %f", j, stand[j]);
    // Moving the planar target must move the sole identically in tilt::fk_foot.
    for (int leg = 0; leg < 2; ++leg) {
        const auto L = static_cast<tilt::Leg>(leg);
        float q0[4] = {0, stand[1], stand[2], stand[3]};
        const auto f0 = tilt::fk_foot(L, q0);
        const struct { float dx, dz; } moves[] = {{+15, 0}, {-15, 0}, {0, +10}, {0, -4}, {+7.5f, +10}};
        for (const auto m : moves) {
            const auto j = legIk(standX() + m.dx, standZ() + m.dz);
            float q[4] = {0, j[0], j[1], j[2]};
            const auto f = tilt::fk_foot(L, q);
            CHECK(std::fabs((f.x - f0.x) - m.dx) < 0.05f && std::fabs((f.z - f0.z) - m.dz) < 0.05f && std::fabs(f.y - f0.y) < 0.05f,
                  "leg %d move (%.1f,%.1f): fk delta (%.2f,%.2f,%.2f)", leg, m.dx, m.dz, f.x - f0.x, f.y - f0.y, f.z - f0.z);
            CHECK(std::fabs(tilt::sole_pitch_rad(q)) < 1e-4f, "sole not flat: %f", tilt::sole_pitch_rad(q));
        }
    }
    std::printf("sign check vs tilt::fk_foot: done\n");
}

// Synthetic rocking input: roll follows the stance side so phases advance.
void stopAndAbort() {
    StepperParams p; p.stride_mm = 15.0f;
    RockingStepper g(p); g.start(0, Leg::kLeft);
    std::uint32_t t = 0; bool requested = false;
    for (; t < 20000 && g.phase() != Phase::kStopped; t += 10) {
        // Fake IMU: tilt toward the stance foot during PUSH/SWING, rate negative in SWING.
        const float s = g.stance() == Leg::kLeft ? 1.0f : -1.0f;
        float roll = 0, rate = 0;
        if (g.phase() == Phase::kPush) { roll = 2.0f * s; rate = 20.0f * s; }
        if (g.phase() == Phase::kSwing) { roll = 4.0f * s; rate = -20.0f * s; }
        g.update(t, roll, rate);
        g.limit(0.01f);
        if (!requested && g.steps() >= 4) { g.requestStop(); requested = true; }
    }
    CHECK(g.phase() == Phase::kStopped, "graceful stop did not finish (phase %s)", phaseName(g.phase()));
    const auto stand = standPose(), tgt = g.target();
    for (int j = 0; j < 8; ++j) CHECK(std::fabs(tgt[j] - stand[j]) < 1e-4f, "stopped target joint %d off stand by %f", j, tgt[j] - stand[j]);
    for (int k = 0; k < 200 && !g.commandAtTarget(); ++k) g.limit(0.01f);
    CHECK(g.commandAtTarget(), "command did not settle at stand");
    std::printf("graceful stop: stopped after %u steps at t=%u ms\n", g.steps(), t);

    RockingStepper a(p); a.start(0, Leg::kLeft);
    for (std::uint32_t k = 0; k < 60; ++k) { a.update(k * 10, 3.0f, 10.0f); a.limit(0.01f); }
    a.abort();
    a.update(700, 0, 0);
    CHECK(a.phase() == Phase::kStopped, "abort did not stop");
    for (int k = 0; k < 100; ++k) a.limit(0.01f);
    CHECK(a.commandAtTarget(), "abort command did not reach stand");
    std::printf("abort: ok\n");
}
}  // namespace

int main(int argc, char** argv) {
    signCheck();
    stopAndAbort();
    for (int i = 1; i < argc; ++i) {
        const std::string path = argv[i];
        const float stride = path.find("stride15") != std::string::npos ? 15.0f : 0.0f;
        golden(argv[i], stride);
    }
    std::printf(g_fail ? "FAILED (%d)\n" : "ALL PASSED\n", g_fail);
    return g_fail ? 1 : 0;
}
