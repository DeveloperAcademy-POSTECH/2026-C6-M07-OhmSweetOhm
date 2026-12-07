#pragma once

#include <algorithm>
#include <cstdint>
#include <cstdlib>

#include "arm/ArmController.h"

class WalkArmController {
public:
    enum class Phase { kStill, kStepping, kDsp };

    explicit WalkArmController(ArmController& arms) : arms_(arms) {}

    // TRANSITION restores the arms to neutral before entering WALK.
    void start(unsigned long now) {
        pose_ = ArmPoses::Neutral;
        last_output_at_ = now;
        settling_ = false;
    }

    void update(bool active, bool stopping, bool stance_left, Phase phase, unsigned long now) {
        if (stopping && phase == Phase::kDsp) settling_ = true;
        moveToward(targetPose(active, stance_left, phase, settling_), now);
    }

    void updateFixedPose(const ArmPose& target, bool stepping, unsigned long now) {
        if (stepping) moveToward(target, now);
        else last_output_at_ = now; // Keep the first increment small after gait settle.
    }

    // True once the goal angles have been sent to all four PWM channels.
    bool moveToward(const ArmPose& target, unsigned long now) {
        const int distance = std::max({
            std::abs(target.leftShoulder - pose_.leftShoulder), std::abs(target.leftArm - pose_.leftArm),
            std::abs(target.rightShoulder - pose_.rightShoulder), std::abs(target.rightArm - pose_.rightArm)
        });
        if (distance == 0) {
            last_output_at_ = now;
            return true;
        }
        // Whole-degree servo API: wait until at least one degree is allowed.
        const int limit = static_cast<int>(std::min(static_cast<float>(distance),
            kMaxRateDegPerS * static_cast<float>(now - last_output_at_) / 1000.0f));
        if (limit == 0) return false;
        const ArmPose next = {
            approach(pose_.leftShoulder, target.leftShoulder, limit),
            approach(pose_.leftArm, target.leftArm, limit),
            approach(pose_.rightShoulder, target.rightShoulder, limit),
            approach(pose_.rightArm, target.rightArm, limit)
        };
        last_output_at_ = now;
        if (!arms_.driveExternal(next, now)) return false;
        pose_ = next;
        return limit == distance;
    }

    void finish(unsigned long now) {
        start(now);
        arms_.driveExternal(ArmPoses::Neutral, now);
    }

private:
    // Tune on the physical robot.
    static constexpr std::uint8_t kShoulderSwing = 25, kArmSway = 10;
    static constexpr float kMaxRateDegPerS = 120.0f;

    static ArmPose targetPose(bool active, bool stance_left, Phase phase, bool settling) {
        if (!active || phase == Phase::kStill || settling) return ArmPoses::Neutral;
        // The stance-side arm moves forward, opposite the swing leg.
        return stance_left ? ArmPose{kShoulderSwing, kArmSway, 0, 0}
                           : ArmPose{0, 0, kShoulderSwing, kArmSway};
    }

    static std::uint8_t approach(int current, int target, int limit) {
        return static_cast<std::uint8_t>(current + std::clamp(target - current, -limit, limit));
    }

    ArmController& arms_;
    ArmPose pose_{};
    unsigned long last_output_at_ = 0;
    bool settling_ = false;
};
