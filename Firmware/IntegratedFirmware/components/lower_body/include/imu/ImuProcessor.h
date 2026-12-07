#pragma once

#include <array>
#include <cstdint>

#include "estimation/DcmEstimator.h"
#include "imu/tilt_mpu6050.h"

namespace tilt::imu {

struct Mounting {
    bool swap_xy = false;
    std::array<int, 3> sign = {1, 1, 1};
    float roll_rad = 0.0f;
    float pitch_rad = 0.0f;
    std::array<float, 3> gyro_bias_counts{};
    bool verified = false;
};

struct CalibrationResult {
    bool completed = false;
    float gravity_norm_g = 0.0f;
    bool z_downward = false;
};

class ImuProcessor {
public:
    static constexpr float kAccelLsbPerG = 8192.0f;
    static constexpr float kGyroLsbPerDps = 65.5f;

    explicit ImuProcessor(const Mounting& mounting = {});
    CalibrationResult process(const ImuRaw& raw, float dt_s);
    void reset();
    void invalidate() { sample_.valid = false; }
    void flipAxis(int axis);
    void swapXY();
    void confirmMapping() { mounting_.verified = true; }
    void startLevelCalibration();
    void cancelLevelCalibration() { level_count_ = -1; }
    const Mounting& mounting() const { return mounting_; }
    const ImuRaw& robotRaw() const { return robot_raw_; }
    const estimation::ImuSample& sample() const { return sample_; }

private:
    ImuRaw mapAxes(const ImuRaw& raw) const;
    ImuRaw applyMounting(const ImuRaw& raw) const;
    void updateRotation();
    Mounting mounting_;
    ComplementaryFilter filter_;
    ImuRaw robot_raw_{};
    estimation::ImuSample sample_{};
    float rotation_[3][3]{};
    static constexpr int kLevelSamples = 100;
    int level_count_ = -1;
    float level_sum_[3]{};
    float gyro_sum_[3]{};
};

}  // namespace tilt::imu
