#include <cmath>
#include <cstdio>
#include <limits>
#include "imu/ImuProcessor.h"

namespace {
int failures = 0;
#define CHECK(condition) do { if (!(condition)) { \
    std::printf("FAIL line %d: %s\n", __LINE__, #condition); ++failures; \
} } while (false)
void testMappingAndBias() {
    tilt::imu::Mounting mounting;
    mounting.swap_xy = true;
    mounting.sign = {-1, 1, 1};
    mounting.gyro_bias_counts = {-20, 10, 30};
    mounting.verified = true;
    tilt::imu::ImuProcessor processor(mounting);
    processor.process({100, 200, 8192, 10, 20, 30}, 0.01f);
    const auto raw = processor.robotRaw();
    CHECK(raw.ax == -200 && raw.ay == 100 && raw.az == 8192);
    CHECK(raw.gx == 0 && raw.gy == 0 && raw.gz == 0);
    CHECK(processor.sample().valid);
    processor.flipAxis(0);
    CHECK(!processor.mounting().verified && processor.mounting().sign[0] == 1);
    processor.confirmMapping();
    CHECK(processor.mounting().verified);
    processor.swapXY();
    CHECK(!processor.mounting().verified && !processor.mounting().swap_xy);
    processor.process({}, std::numeric_limits<float>::quiet_NaN());
    CHECK(!processor.sample().valid);
}
void testCalibrationAndRotation() {
    tilt::imu::ImuProcessor processor;
    processor.startLevelCalibration();
    tilt::ImuRaw raw{820, -410, 8192, 120, -60, 30};
    tilt::imu::CalibrationResult result;
    for (int i = 0; i < 100; ++i) {
        result = processor.process(raw, 0.01f);
        CHECK(result.completed == (i == 99));
    }
    CHECK(!result.z_downward);
    CHECK(result.gravity_norm_g > 1 && result.gravity_norm_g < 1.01f);
    const auto& mounting = processor.mounting();
    CHECK(mounting.gyro_bias_counts[0] == 120 && mounting.gyro_bias_counts[1] == -60);
    CHECK(std::fabs(processor.sample().roll_rad) < 0.001f);
    CHECK(std::fabs(processor.sample().pitch_rad) < 0.001f);
    CHECK(processor.robotRaw().gx == 0 && processor.robotRaw().gy == 0);
    CHECK(!processor.process(raw, 0.01f).completed);
    processor.reset();
    CHECK(!processor.sample().valid);
    CHECK(processor.mounting().gyro_bias_counts[0] == 120);
}
void testSaturation() {
    tilt::imu::Mounting mounting;
    mounting.sign = {-1, 1, 1};
    tilt::imu::ImuProcessor processor(mounting);
    processor.process({INT16_MIN, 0, 8192, INT16_MIN, 0, 0}, 0.01f);
    CHECK(processor.robotRaw().ax == INT16_MAX);
    CHECK(processor.robotRaw().gx == INT16_MAX);
}
}
int main() {
    testMappingAndBias(); testCalibrationAndRotation(); testSaturation();
    std::printf("IMU processor tests: %d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
