#include "imu/ImuProcessor.h"

#include <algorithm>
#include <cmath>

namespace tilt::imu {
namespace {
std::int16_t signedCount(std::int16_t value, int sign) {
    if (sign >= 0) return value;
    return value == INT16_MIN ? INT16_MAX : static_cast<std::int16_t>(-value);
}
std::int16_t toCounts(float value) {
    const long rounded = std::lround(value);
    return static_cast<std::int16_t>(std::clamp<long>(rounded, INT16_MIN, INT16_MAX));
}
}  // namespace

ImuProcessor::ImuProcessor(const Mounting& mounting) : mounting_(mounting) {
    updateRotation();
}

void ImuProcessor::reset() {
    filter_.reset();
    robot_raw_ = {};
    sample_ = {};
    level_count_ = -1;
}

ImuRaw ImuProcessor::mapAxes(const ImuRaw& raw) const {
    ImuRaw result = raw;
    if (mounting_.swap_xy) {
        result.ax = raw.ay; result.ay = raw.ax;
        result.gx = raw.gy; result.gy = raw.gx;
    }
    result.ax = signedCount(result.ax, mounting_.sign[0]);
    result.ay = signedCount(result.ay, mounting_.sign[1]);
    result.az = signedCount(result.az, mounting_.sign[2]);
    result.gx = signedCount(result.gx, mounting_.sign[0]);
    result.gy = signedCount(result.gy, mounting_.sign[1]);
    result.gz = signedCount(result.gz, mounting_.sign[2]);
    return result;
}

void ImuProcessor::updateRotation() {
    const float cr = std::cos(mounting_.roll_rad), sr = std::sin(mounting_.roll_rad);
    const float cp = std::cos(mounting_.pitch_rad), sp = std::sin(mounting_.pitch_rad);
    const float matrix[3][3] = {{cp, sp * sr, sp * cr}, {0.0f, cr, -sr}, {-sp, cp * sr, cp * cr}};
    for (int row = 0; row < 3; ++row)
        for (int col = 0; col < 3; ++col) rotation_[row][col] = matrix[row][col];
}

ImuRaw ImuProcessor::applyMounting(const ImuRaw& raw) const {
    const float accel[] = {float(raw.ax), float(raw.ay), float(raw.az)};
    const float gyro[] = {float(raw.gx), float(raw.gy), float(raw.gz)};
    float a[3]{}, g[3]{};
    for (int row = 0; row < 3; ++row) {
        a[row] = rotation_[row][0] * accel[0] + rotation_[row][1] * accel[1] + rotation_[row][2] * accel[2];
        g[row] = rotation_[row][0] * gyro[0] + rotation_[row][1] * gyro[1] + rotation_[row][2] * gyro[2];
    }
    return {toCounts(a[0]), toCounts(a[1]), toCounts(a[2]), toCounts(g[0]), toCounts(g[1]), toCounts(g[2])};
}

void ImuProcessor::flipAxis(int axis) {
    if (axis < 0 || axis >= 3) return;
    mounting_.sign[axis] = -mounting_.sign[axis];
    mounting_.verified = false;
    filter_.reset();
}

void ImuProcessor::swapXY() {
    mounting_.swap_xy = !mounting_.swap_xy;
    mounting_.verified = false;
    filter_.reset();
}

void ImuProcessor::startLevelCalibration() {
    level_count_ = 0;
    std::fill_n(level_sum_, 3, 0.0f);
    std::fill_n(gyro_sum_, 3, 0.0f);
}

CalibrationResult ImuProcessor::process(const ImuRaw& raw, float dt_s) {
    CalibrationResult result;
    if (!std::isfinite(dt_s) || dt_s <= 0.0f) {
        invalidate();
        return result;
    }
    const ImuRaw mapped = mapAxes(raw);
    if (level_count_ >= 0) {
        level_sum_[0] += mapped.ax; level_sum_[1] += mapped.ay; level_sum_[2] += mapped.az;
        gyro_sum_[0] += mapped.gx; gyro_sum_[1] += mapped.gy; gyro_sum_[2] += mapped.gz;
        if (++level_count_ >= kLevelSamples) {
            const float ax = level_sum_[0] / kLevelSamples;
            const float ay = level_sum_[1] / kLevelSamples;
            const float az = level_sum_[2] / kLevelSamples;
            result.completed = true;
            result.gravity_norm_g = std::sqrt(ax * ax + ay * ay + az * az) / kAccelLsbPerG;
            result.z_downward = az <= 0.0f;
            mounting_.roll_rad = std::atan2(ay, az);
            mounting_.pitch_rad = std::atan2(-ax, std::sqrt(ay * ay + az * az));
            for (int axis = 0; axis < 3; ++axis) mounting_.gyro_bias_counts[axis] = gyro_sum_[axis] / kLevelSamples;
            updateRotation();
            filter_.reset();
            level_count_ = -1;
        }
    }
    ImuRaw unbiased = mapped;
    unbiased.gx = toCounts(float(mapped.gx) - mounting_.gyro_bias_counts[0]);
    unbiased.gy = toCounts(float(mapped.gy) - mounting_.gyro_bias_counts[1]);
    unbiased.gz = toCounts(float(mapped.gz) - mounting_.gyro_bias_counts[2]);
    robot_raw_ = applyMounting(unbiased);
    const Attitude attitude = filter_.update(robot_raw_, dt_s);
    sample_.roll_rad = attitude.roll_rad;
    sample_.pitch_rad = attitude.pitch_rad;
    sample_.gyro_rad_s[0] = gyro_to_rad_s(robot_raw_.gx);
    sample_.gyro_rad_s[1] = gyro_to_rad_s(robot_raw_.gy);
    sample_.gyro_rad_s[2] = gyro_to_rad_s(robot_raw_.gz);
    sample_.valid = true;
    return result;
}

}  // namespace tilt::imu
