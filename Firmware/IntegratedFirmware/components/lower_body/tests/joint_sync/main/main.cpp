#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "config/HardwareConfig.h"
#include "driver/usb_serial_jtag.h"
#include "esp_err.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "leg_actuator/Sts3215Bus.h"
#include "pose/PoseTable.h"

namespace {

namespace hardware = tilt::config::hardware;

constexpr std::int64_t kSamplePeriodUs = 50'000;
constexpr std::int64_t kHeartbeatTimeoutUs = 500'000;
constexpr std::uint16_t kJogSpeed = 100;
constexpr std::int64_t kHomeTimeoutUs = 15'000'000;
constexpr float kHomeToleranceRad = tilt::DEG2RAD;
// A small encoder overshoot can be recovered by moving directly back toward zero.
constexpr float kHomeRecoveryRad = 5.0f * tilt::DEG2RAD;
constexpr int kHomeStableSamples = 3;

enum class HomeState { Moving, Ready, Releasing, Idle, Fault };
using JointTicks = std::array<std::uint16_t, tilt::NUM_JOINTS>;

struct TorqueCheck {
    std::uint8_t id = 0;
    esp_err_t write_result = ESP_OK;
    esp_err_t read_result = ESP_OK;
    std::uint8_t status = 0;
    std::uint8_t value = 0xff;
};
constexpr std::uint8_t kTorqueEnableAddress = 40;  // STS3215 Torque Enable register
constexpr float kMicroradiansPerRadian = 1'000'000.0f;

tilt::sts3215::Sts3215Bus bus({
    hardware::kServoUartPort,
    hardware::kServoUartTxPin,
    hardware::kServoUartRxPin,
    hardware::kServoUartBaudRate,
    hardware::kServoResponseTimeoutMs,
    hardware::kServoRxBufferSize,
    hardware::kServoTxBufferSize,
});

int armed_joint = -1;
long target_sequence = 0;
float requested_rad = 0;
float model_min_rad = 0;
float model_max_rad = 0;
std::int64_t last_heartbeat = 0;
std::int64_t next_sample = 0;
long stop_sequence = 0;
HomeState home_state = HomeState::Fault;
const char* home_fault = "servo_initialization_failed";
std::int64_t home_deadline = 0;
int home_stable_samples = 0;
bool torque_off_confirmed = false;
int home_blocked_joint = -1;
float home_blocked_rad = 0.0f;
TorqueCheck home_enable_failure{};
TorqueCheck home_release_failure{};

void sendLine(const char* line) {
    // A stalled or disconnected host must not block the torque watchdog.
    usb_serial_jtag_write_bytes(line, std::strlen(line), 0);
}

void error(long sequence, const char* reason) {
    char line[96];
    std::snprintf(line, sizeof(line), "@JS error %ld %s\n", sequence, reason);
    sendLine(line);
}

void report(const char* event, long sequence, int joint, std::uint16_t tick) {
    char line[96];
    std::snprintf(line, sizeof(line), "@JS %s %ld %u %lld %u %.9f\n", event, sequence,
                static_cast<unsigned>(tilt::SERVO_ID[joint]),
                static_cast<long long>(esp_timer_get_time()),
                static_cast<unsigned>(tick), tilt::pose::tickToRad(joint, tick));
    sendLine(line);
}

bool setTorqueChecked(std::uint8_t id, bool enabled, TorqueCheck* failure = nullptr) {
    TorqueCheck check{};
    check.id = id;
    check.write_result = bus.setTorque(id, enabled);
    vTaskDelay(1);  // Give the servo time to apply the write before reading back.
    check.read_result = bus.readRegister(id, kTorqueEnableAddress, &check.value,
                                         sizeof(check.value), &check.status);
    // A valid status packet can contain both an alarm and a verified torque-off value.
    const bool confirmed = enabled
        ? check.write_result == ESP_OK && check.read_result == ESP_OK && check.value == 1
        : check.value == 0 &&
            (check.read_result == ESP_OK || (check.read_result == ESP_FAIL && check.status != 0));
    if (!confirmed && failure != nullptr) *failure = check;
    return confirmed;
}

void reportOff(long sequence) {
    char line[32];
    std::snprintf(line, sizeof(line), "@JS off %ld\n", sequence);
    sendLine(line);
}

bool readPose(JointTicks& ticks) {
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        if (bus.readPosition(tilt::SERVO_ID[joint], ticks[joint]) != ESP_OK) return false;
    }
    return true;
}

bool atHome(const JointTicks& ticks) {
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        if (std::abs(tilt::pose::tickToRad(joint, ticks[joint])) > kHomeToleranceRad) return false;
    }
    return true;
}

void releaseHome(const char* fault) {
    armed_joint = -1;
    home_state = HomeState::Releasing;
    home_fault = fault;
    bus.setTorque(tilt::sts3215::kBroadcastId, false);
    next_sample = esp_timer_get_time();
}

void beginHome() {
    home_state = HomeState::Fault;
    stop_sequence = 0;
    home_stable_samples = 0;
    home_blocked_joint = -1;
    home_enable_failure = {};
    home_release_failure = {};
    JointTicks measured{}, target{};
    const auto home = tilt::pose::homePose();
    int bad_joint = -1;
    if (!readPose(measured)) {
        home_fault = "home_position_read_failed";
        return;
    }
    if (!tilt::pose::withinLimits(home, bad_joint)) {
        home_fault = "invalid_home_target";
        return;
    }
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        const float angle = tilt::pose::tickToRad(joint, measured[joint]);
        const auto& limit = tilt::jointLimit(joint);
        if (angle < limit.minimum_rad - kHomeRecoveryRad ||
            angle > limit.maximum_rad + kHomeRecoveryRad) {
            home_fault = "home_start_outside_limits";
            home_blocked_joint = joint;
            home_blocked_rad = angle;
            return;
        }
        if (!tilt::pose::radToTick(joint, home[joint], target[joint])) {
            home_fault = "invalid_home_target";
            return;
        }
    }
    if (bus.syncWritePositions(tilt::SERVO_ID, measured.data(), measured.size()) != ESP_OK) {
        home_fault = "home_hold_write_failed";
        return;
    }
    torque_off_confirmed = false;
    for (const auto id : tilt::SERVO_ID) {
        if (!setTorqueChecked(id, true, &home_enable_failure)) {
            releaseHome("home_torque_on_unconfirmed");
            return;
        }
    }
    if (bus.syncWritePositions(tilt::SERVO_ID, target.data(), target.size(), kJogSpeed) != ESP_OK) {
        releaseHome("home_target_write_failed");
        return;
    }
    home_state = HomeState::Moving;
    home_fault = nullptr;
    next_sample = esp_timer_get_time();
    home_deadline = next_sample + kHomeTimeoutUs;
}

void serviceHome() {
    const auto now = esp_timer_get_time();
    if (now < next_sample) return;
    next_sample = now + kSamplePeriodUs;
    JointTicks measured{};
    if (home_state == HomeState::Moving) {
        if (now >= home_deadline) {
            releaseHome("home_timeout");
        } else if (!readPose(measured)) {
            releaseHome("home_position_read_failed");
        } else {
            home_stable_samples = atHome(measured) ? home_stable_samples + 1 : 0;
            if (home_stable_samples >= kHomeStableSamples) {
                home_state = HomeState::Ready;
            }
        }
        return;
    }

    home_release_failure = {};
    for (const auto id : tilt::SERVO_ID) {
        TorqueCheck failure{};
        if (!setTorqueChecked(id, false, &failure) && home_release_failure.id == 0) {
            home_release_failure = failure;
        }
    }
    if (home_release_failure.id != 0) return;
    torque_off_confirmed = true;
    home_state = home_fault == nullptr ? HomeState::Idle : HomeState::Fault;
    reportOff(stop_sequence);
}

void reportPose(long sequence) {
    char line[160];
    if (home_state != HomeState::Ready) {
        const char* status = home_state == HomeState::Moving ? "homing"
            : home_state == HomeState::Releasing ? "home_releasing"
            : home_state == HomeState::Idle ? "home_idle" : home_fault;
        const auto& torque_failure = home_state == HomeState::Releasing
            ? home_release_failure : home_enable_failure;
        if (torque_failure.id != 0) {
            std::snprintf(line, sizeof(line), "@JS boot %ld %s %u %s %s %u %u\n",
                          sequence, status, static_cast<unsigned>(torque_failure.id),
                          esp_err_to_name(torque_failure.write_result),
                          esp_err_to_name(torque_failure.read_result),
                          static_cast<unsigned>(torque_failure.status),
                          static_cast<unsigned>(torque_failure.value));
        } else if (home_state == HomeState::Fault && home_blocked_joint >= 0) {
            const auto& limit = tilt::jointLimit(home_blocked_joint);
            std::snprintf(line, sizeof(line), "@JS boot %ld %s %u %.6f %.6f %.6f\n",
                          sequence, status,
                          static_cast<unsigned>(tilt::SERVO_ID[home_blocked_joint]),
                          home_blocked_rad / tilt::DEG2RAD, limit.minimum_rad / tilt::DEG2RAD,
                          limit.maximum_rad / tilt::DEG2RAD);
        } else {
            std::snprintf(line, sizeof(line), "@JS boot %ld %s\n", sequence, status);
        }
        sendLine(line);
        return;
    }
    if (armed_joint >= 0) {
        error(sequence, "stop_before_pose");
        return;
    }
    JointTicks measured{};
    if (!readPose(measured)) {
        error(sequence, "pose_read_failed");
        return;
    }
    int used = std::snprintf(line, sizeof(line), "@JS pose_jog %ld", sequence);
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        used += std::snprintf(line + used, sizeof(line) - used, " %.9f",
                             tilt::pose::tickToRad(joint, measured[joint]));
    }
    std::snprintf(line + used, sizeof(line) - used, "\n");
    sendLine(line);
}

void stop(long sequence = 0) {
    stop_sequence = sequence;
    if (home_state == HomeState::Releasing) return;
    if (torque_off_confirmed) {
        reportOff(sequence);
        return;
    }
    releaseHome(home_state == HomeState::Fault ? home_fault : nullptr);
}

bool holdSelectedJoint() {
    if (home_state != HomeState::Ready || armed_joint < 0) return true;
    const auto id = tilt::SERVO_ID[armed_joint];
    std::uint16_t tick = 0;
    if (bus.readPosition(id, tick) != ESP_OK || bus.writePosition(id, tick, kJogSpeed) != ESP_OK) {
        return false;
    }
    armed_joint = -1;
    return true;
}

void switchJoint(long sequence) {
    if (!holdSelectedJoint()) {
        error(sequence, "switch_hold_failed");
        return;
    }
    reportPose(sequence);
}

bool withinLimits(int joint, float rad) {
    const auto& limit = tilt::jointLimit(joint);
    return std::isfinite(rad) && rad >= limit.minimum_rad &&
           rad <= limit.maximum_rad && rad >= model_min_rad && rad <= model_max_rad;
}

void arm(long sequence, int joint, long lower_urad, long upper_urad) {
    if (home_state != HomeState::Ready) {
        error(sequence, "home_not_ready");
        return;
    }
    if (armed_joint >= 0) {
        error(sequence, "stop_before_arming");
        return;
    }
    if (lower_urad >= upper_urad || lower_urad < -4'000'000 || upper_urad > 4'000'000) {
        error(sequence, "invalid_model_limits");
        return;
    }
    const auto id = tilt::SERVO_ID[joint];
    std::uint16_t tick = 0;
    if (bus.readPosition(id, tick) != ESP_OK) {
        error(sequence, "position_read_failed");
        return;
    }
    model_min_rad = static_cast<float>(lower_urad) / kMicroradiansPerRadian;
    model_max_rad = static_cast<float>(upper_urad) / kMicroradiansPerRadian;
    requested_rad = tilt::pose::tickToRad(joint, tick);
    if (!withinLimits(joint, requested_rad)) {
        error(sequence, "start_outside_limits");
        return;
    }
    // HOME already enabled torque on all joints. Selection only sets the jog origin.
    armed_joint = joint;
    last_heartbeat = esp_timer_get_time();
    target_sequence = sequence;
    next_sample = esp_timer_get_time();
    report("armed", sequence, joint, tick);
}

void jog(long sequence, int joint, long direction) {
    if (home_state != HomeState::Ready || joint != armed_joint) {
        error(sequence, "joint_not_armed");
        return;
    }
    if (direction != -1 && direction != 1) {
        error(sequence, "invalid_step");
        return;
    }
    const float target_rad = requested_rad + static_cast<float>(direction) * tilt::DEG2RAD;
    std::uint16_t tick = 0;
    if (!withinLimits(joint, target_rad) || !tilt::pose::radToTick(joint, target_rad, tick) ||
        !withinLimits(joint, tilt::pose::tickToRad(joint, tick))) {
        error(sequence, "joint_limit");
        return;
    }
    if (bus.writePosition(tilt::SERVO_ID[joint], tick, kJogSpeed) != ESP_OK) {
        armed_joint = -1;
        error(sequence, "position_write_failed");
        return;
    }
    requested_rad = target_rad;
    target_sequence = sequence;
    report("target", sequence, joint, tick);
}

bool parseNumber(char*& cursor, long& value) {
    char* end = nullptr;
    value = std::strtol(cursor, &end, 10);
    if (end == cursor || (*end != ' ' && *end != '\0')) return false;
    cursor = end;
    return true;
}

void handleLine(char* line) {
    if (std::strcmp(line, "H") == 0) {
        last_heartbeat = esp_timer_get_time();
        return;
    }
    const char command = line[0];
    if (std::strchr("ASPRUJ", command) == nullptr || line[1] != ' ') {
        error(0, "invalid_command");
        return;
    }
    char* cursor = line + 2;
    long sequence = 0;
    if (!parseNumber(cursor, sequence) || sequence <= 0) {
        error(0, "invalid_command");
        return;
    }
    const bool arming = command == 'A';
    if (!arming && command != 'J') {
        if (*cursor != '\0') {
            error(sequence, "invalid_command");
        } else if (command == 'S') {
            stop(sequence);
        } else if (command == 'U') {
            switchJoint(sequence);
        } else {
            if (command == 'R' &&
                (home_state == HomeState::Idle || (home_state == HomeState::Fault && torque_off_confirmed))) {
                beginHome();
            }
            reportPose(sequence);
        }
        return;
    }
    long id = 0, first = 0, second = 0;
    if (!parseNumber(cursor, id) || !parseNumber(cursor, first) ||
        (arming && !parseNumber(cursor, second)) || *cursor != '\0') {
        error(sequence, "invalid_command");
        return;
    }
    for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
        if (tilt::SERVO_ID[joint] != id) continue;
        if (arming) arm(sequence, joint, first, second);
        else jog(sequence, joint, first);
        return;
    }
    error(sequence, "unknown_servo");
}

void serviceServo() {
    if (armed_joint < 0) return;
    const auto now = esp_timer_get_time();
    if (now < next_sample) return;

    next_sample = now + kSamplePeriodUs;
    std::uint16_t tick = 0;
    if (bus.readPosition(tilt::SERVO_ID[armed_joint], tick) != ESP_OK) {
        armed_joint = -1;
        error(0, "position_read_failed");
        return;
    }
    report("sample", target_sequence, armed_joint, tick);
}

void serviceState() {
    const auto now = esp_timer_get_time();
    if (home_state == HomeState::Ready && armed_joint >= 0 &&
        now - last_heartbeat >= kHeartbeatTimeoutUs) {
        holdSelectedJoint();
        armed_joint = -1;
    }
    if (home_state == HomeState::Moving || home_state == HomeState::Releasing) serviceHome();
    else if (home_state == HomeState::Ready) serviceServo();
}

}  // namespace

extern "C" void app_main() {
    auto console = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT();
    const auto usb_result = usb_serial_jtag_driver_install(&console);
    if (usb_result != ESP_OK && usb_result != ESP_ERR_INVALID_STATE) return;
    if (bus.initialize() == ESP_OK &&
        bus.setTorqueAll(tilt::SERVO_ID, tilt::NUM_JOINTS, false) == ESP_OK) {
        beginHome();
    }

    char line[80]{};
    std::size_t size = 0;
    bool discard = false;
    while (true) {
        serviceState();
        std::uint8_t input[64];
        const int received = usb_serial_jtag_read_bytes(input, sizeof(input), 0);
        for (int i = 0; i < received; ++i) {
            const auto byte = input[i];
            if (byte == '\n') {
                if (!discard && size != 0) {
                    line[size] = '\0';
                    handleLine(line);
                }
                size = 0;
                discard = false;
            } else if (byte == '\r') {
                continue;
            } else if (byte < 32 || byte > 126 || size == sizeof(line) - 1) {
                discard = true;
            } else if (!discard) {
                line[size++] = static_cast<char>(byte);
            }
        }
        vTaskDelay(1);
    }
}
