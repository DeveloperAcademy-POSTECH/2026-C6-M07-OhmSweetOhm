#pragma once
#include <algorithm>
#include <cstdint>
#include "pose/JointMap.h"

namespace tilt::pose {
struct TransitionSample {
    JointArray position_rad{};
    float blend = 0.0f;
    bool complete = false;
};
class JointTransition {
public:
    void begin(const JointArray& from, const JointArray& target, std::uint32_t duration_ms) {
        from_ = from; target_ = target; duration_ms_ = duration_ms; elapsed_ms_ = 0;
        sample_ = {from, 0.0f, false};
    }
    void cancel() { duration_ms_ = 0; sample_.complete = false; }
    TransitionSample advance(std::uint32_t dt_ms) {
        if (duration_ms_ == 0) return sample_;
        elapsed_ms_ += std::min(dt_ms, duration_ms_ - elapsed_ms_);
        const float s = float(elapsed_ms_) / duration_ms_;
        sample_.blend = s * s * s * (10.0f + s * (-15.0f + 6.0f * s));
        for (int j = 0; j < NUM_JOINTS; ++j)
            sample_.position_rad[j] = from_[j] + (target_[j] - from_[j]) * sample_.blend;
        sample_.complete = elapsed_ms_ == duration_ms_;
        return sample_;
    }
private:
    JointArray from_{}, target_{};
    TransitionSample sample_;
    std::uint32_t duration_ms_ = 0, elapsed_ms_ = 0;
};
}  // namespace tilt::pose
