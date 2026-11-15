#include "CharacterController.h"
#include "NFCBridge.h"
#include "PhoneAttachmentSensor.h"
#include "arm/ArmController.h"
#include "arm/WalkArmController.h"
#include "ble/BLEController.h"
#include "ble/BinaryProtocolV1.h"
#include "config/AppConfig.h"
#include "config/ImuMountingConfig.h"
#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "core/SystemTime.h"
#include "ear/EarController.h"
#include "hardware/ServoOutput.h"
#include "head_pitch/HeadPitchController.h"
#include "leg/LegController.h"
#include "locomotion/LowerBodyService.h"
#include "imu/tilt_mpu6050.h"
#include "driver/usb_serial_jtag.h"
#include "driver/usb_serial_jtag_vfs.h"
#include "esp_attr.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include <cstdio>

using SystemTime::millis;
using namespace tilt::locomotion;
namespace {
constexpr char TAG[] = "IntegratedFirmware";
const ModeConfig config;
constexpr WalkPlan kWalkActionPlan{AppConfig::WALK_ACTION_STEPS, AppConfig::WALK_ACTION_STRIDE_MM};
constexpr auto kWalkActionArms = WalkArmStyle::kHug;
constexpr auto kWalkNoArmsArms = WalkArmStyle::kNeutral;
constexpr ArmPose kHugPose{
    AppConfig::WALK_ACTION_SHOULDER_DEG, AppConfig::WALK_ACTION_ARM_SPREAD_DEG,
    AppConfig::WALK_ACTION_SHOULDER_DEG, AppConfig::WALK_ACTION_ARM_SPREAD_DEG
};
EarController ears;
ArmController arms;
WalkArmController walkArms(arms);
HeadPitchController headPitch;
LegController legs;
CharacterController character(ears, arms, headPitch, legs);
BLEController bleController;
PhoneAttachmentSensor phoneAttachmentSensor;
ServoOutput leftShoulder, leftArm, rightShoulder, rightArm;
DRAM_ATTR tilt::diagnostics::DiagnosticLog diagnosticLog;
tilt::diagnostics::TaggedLog taggedLog(diagnosticLog, esp_timer_get_time);
tilt::runtime::LowerBodyRuntime runtime(tilt::config::defaultImuMounting());
bool consoleReady = false, upperReady = false, serviceReady = false;
bool requestFailed = false;
bool walkHeadApplied = false;
int readConsole(std::uint8_t* data, std::size_t capacity) {
    return consoleReady ? usb_serial_jtag_read_bytes(data, capacity, 0) : 0;
}
LowerBodyService service(runtime, taggedLog, config, readConsole);
RobotModeMachine modes(config);

void logTask(void*) {
    tilt::diagnostics::DiagnosticLog::Line line;
    std::uint32_t drops = 0;
    while (true) {
        if (!diagnosticLog.pop(line)) { vTaskDelay(1); continue; }
        const auto next = diagnosticLog.dropped();
        if (next != drops) { std::printf("Log warning: %lu lines dropped\n", static_cast<unsigned long>(next)); drops = next; }
        std::fwrite(line.text, 1, line.size, stdout);
    }
}
void initializeConsole() {
    taggedLog.setBootTime(esp_timer_get_time());
    usb_serial_jtag_driver_config_t options = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT();
    options.tx_buffer_size = 4096; options.rx_buffer_size = 256;
    const auto result = usb_serial_jtag_driver_install(&options);
    consoleReady = result == ESP_OK;
    if (consoleReady) usb_serial_jtag_vfs_use_driver();
    else ESP_LOGE(TAG, "USB console init failed: %s", esp_err_to_name(result));
    std::setvbuf(stdout, nullptr, _IONBF, 0);
    if (xTaskCreate(logTask, "robot_log", 4096, nullptr, 1, nullptr) != pdPASS)
        ESP_LOGE(TAG, "Diagnostic log task creation failed");
}
void execute(const ModeActions& actions) {
    for (std::size_t i = 0; i < actions.size; ++i) {
        const auto& action = actions.items[i];
        switch (action.type) {
            case ModeActionType::kService:
                if (!serviceReady || !service.send(action.request)) requestFailed = true;
                break;
            case ModeActionType::kBeginLegs:
                if (!legs.begin()) ESP_LOGW(TAG, "Leg emotion motion unavailable; continuing with upper body");
                break;
            case ModeActionType::kStopLegs: legs.emergencyStop(); break;
            case ModeActionType::kReleaseUpper: if (upperReady) character.releaseUpperBody(); break;
            case ModeActionType::kRestoreUpper:
                if (!upperReady || modes.mode() == RobotMode::kEStop) break;
                if (modes.mode() == RobotMode::kTransition ||
                    (leftShoulder.attached() && leftArm.attached() && rightShoulder.attached() && rightArm.attached())) {
                    character.restoreUpperBody();
                } else {
                    // Recovery must leave lazy arm channel allocation to the next motion.
                    ears.restoreNeutral();
                    headPitch.restoreNeutral();
                }
                break;
            case ModeActionType::kSuspendNfc: NFCBridge::setSuspended(true); break;
            case ModeActionType::kResumeNfc: NFCBridge::setSuspended(false); break;
            case ModeActionType::kIdleOff: ears.setIdleEnabled(false); break;
            case ModeActionType::kIdleOn: ears.setIdleEnabled(true); break;
            case ModeActionType::kDropCommand: ESP_LOGI(TAG, "Dropped emotion/action outside EMOTION"); break;
            case ModeActionType::kWalkLevelDone: ESP_LOGI(TAG, "walk pre-level: L done"); break;
            case ModeActionType::kWalkCheckDone: ESP_LOGI(TAG, "walk pre-level: k confirmed"); break;
            case ModeActionType::kRecoveryExhausted:
                ESP_LOGW(TAG, "auto recovery exhausted (%u failures); press r", unsigned(config.auto_recover_max_failures));
                break;
            case ModeActionType::kWalkPreLevelFailed: {
                const auto s = service.imu();
                ESP_LOGW(TAG, "walk pre-level failed: timeout, valid=%d roll=%.2f pitch=%.2f gyro=%.2f g=%.3f z-up=%d",
                    int(s.valid), double(s.roll_deg), double(s.pitch_deg), double(s.gyro_dps), double(s.gravity_g), int(s.z_up));
                break;
            }
            case ModeActionType::kRejected: ESP_LOGW(TAG, "Mode request rejected/cancelled: mode=%s stage=%s IMU=%d checked=%d",
                RobotModeMachine::name(modes.mode()), RobotModeMachine::name(modes.stage()), int(service.imu().valid), int(service.imu().mapping_checked)); break;
        }
    }
}
void updateModes(bool publish_context) {
    service.beatMain();
    ServiceEvent events[17]{}; std::size_t count = 0;
    while (count < 16 && service.poll(events[count])) {
        auto& event = events[count++];
        if (event.type == ServiceEventType::kConsole &&
            (event.console == ConsoleRequest::kWalkAction || event.console == ConsoleRequest::kWalkActionNoArms)) {
            event.walk_arms = event.console == ConsoleRequest::kWalkActionNoArms ? kWalkNoArmsArms : kWalkActionArms;
            event.console = ConsoleRequest::kWalk;
            event.plan = kWalkActionPlan;
        }
    }
    if (requestFailed) { requestFailed = false; events[count++] = {ServiceEventType::kEStop, 0, false, StopCause::kProtocol}; }
    ModeFacts facts;
    facts.imu = service.imu(); facts.heartbeat = service.heartbeat();
    facts.now_ms = esp_timer_get_time() / 1000;
    facts.character_busy = character.isBusy(); facts.legs_playing = legs.isPlaying(); facts.legs_ready = legs.isReady();
    facts.nfc_suspended = NFCBridge::isSuspended();
    const auto oldMode = modes.mode(); const auto oldStage = modes.stage(); const auto oldOwner = modes.owner();
    execute(modes.update(facts, events, count));
    if (oldMode != RobotMode::kWalk && modes.mode() == RobotMode::kWalk) walkArms.start(millis());
    if (oldMode == RobotMode::kWalk && modes.mode() == RobotMode::kTransition) walkArms.finish(millis());
    if (oldMode != RobotMode::kWalk && modes.mode() == RobotMode::kWalk) walkHeadApplied = false;
    if (oldMode == RobotMode::kWalk && modes.mode() != RobotMode::kWalk) {
        // The release acknowledgement arrives on a later update. Restore here
        // before EMOTION can accept any BLE or NFC command.
        if (modes.mode() == RobotMode::kTransition && walkHeadApplied) {
            headPitch.restoreNeutral();
            ESP_LOGI(TAG, "walk head restored");
        }
        // E-STOP releases PWM via kReleaseUpper. Recovery restores neutral.
        walkHeadApplied = false;
    }
    if (oldMode != modes.mode() || oldStage != modes.stage() || oldOwner != modes.owner())
        ESP_LOGI(TAG, "mode=%s stage=%s lease=%s cause=%s", RobotModeMachine::name(modes.mode()),
            RobotModeMachine::name(modes.stage()), RobotModeMachine::name(modes.owner()), RobotModeMachine::name(modes.cause()));
    if (publish_context && serviceReady && !service.context(modes.mode(), modes.stage(), modes.owner(), modes.cause(), !character.isBusy()))
        requestFailed = true;
}
void dropOrPlay(Emotion emotion) {
    if (modes.acceptsEmotions()) character.play(emotion);
    else ESP_LOGI(TAG, "Dropped emotion %u in %s", unsigned(emotion), RobotModeMachine::name(modes.mode()));
}
}  // namespace

extern "C" void app_main() {
    vTaskDelay(pdMS_TO_TICKS(config.power_settle_ms));
    initializeConsole();
    // Application lifetime bus, shared by IMU and NFC even if one sensor fails.
    const auto sensorBus = tilt::create_sensor_i2c_bus();
    if (sensorBus) {
        ESP_LOGI(TAG, "Created shared I2C%d bus on SDA GPIO%d / SCL GPIO%d",
                 tilt::IMU_I2C_PORT, tilt::IMU_SDA_PIN, tilt::IMU_SCL_PIN);
    }
    service.initialize(sensorBus);
    serviceReady = service.start();
    if (!serviceReady) {
        ESP_LOGE(TAG, "lower_body task creation failed; E-STOP");
        const ServiceEvent failure{ServiceEventType::kBootDone, 0, false, StopCause::kBoot};
        ModeFacts facts; facts.now_ms = esp_timer_get_time()/1000;
        execute(modes.update(facts, &failure, 1));
    }
    while (serviceReady && (modes.mode() == RobotMode::kBoot)) {
        updateModes(false); vTaskDelay(1);
    }

    // Preserve original upper-body initialization order and lazy arm attachment.
    leftShoulder.setPeriodHertz(50);
    leftShoulder.attach(AppConfig::LEFT_SHOULDER_PIN, AppConfig::SHOULDER_SERVO_MIN_US, AppConfig::SHOULDER_SERVO_MAX_US);
    ears.begin(); arms.begin(leftShoulder, leftArm, rightShoulder, rightArm); headPitch.begin(); upperReady = true;
    if (modes.mode() == RobotMode::kEStop) character.releaseUpperBody();
    const bool sensorReady = phoneAttachmentSensor.begin();
    if (!sensorReady) ESP_LOGE(TAG, "Phone attachment sensor initialization failed; continuing without it");
    auto lastPhoneState = phoneAttachmentSensor.getState();
    if (sensorReady) bleController.updatePhoneAttachmentState(lastPhoneState == PhoneAttachmentSensor::State::ATTACHED);
    if (!bleController.begin()) ESP_LOGE(TAG, "BLE initialization failed");
    if (!NFCBridge::start(sensorBus)) ESP_LOGE(TAG, "NFC task creation failed");

    while (true) {
        phoneAttachmentSensor.update();
        const auto phoneState = phoneAttachmentSensor.getState();
        if (sensorReady && phoneState != lastPhoneState) {
            lastPhoneState = phoneState;
            bleController.updatePhoneAttachmentState(phoneState == PhoneAttachmentSensor::State::ATTACHED);
        }
        // Remember whether commands arrived before the handoff completed this tick.
        const bool commandsAllowed = modes.acceptsEmotions();
        updateModes(true);
        std::uint8_t nfcEmotion = 0;
        // Drain even while stopped; a queued walk/E-STOP command must never play later.
        while (NFCBridge::pollEmotion(nfcEmotion)) {
            if (commandsAllowed && isValidEmotion(nfcEmotion)) dropOrPlay(static_cast<Emotion>(nfcEmotion));
            else ESP_LOGI(TAG, "Dropped NFC emotion in %s", RobotModeMachine::name(modes.mode()));
        }
        CharacterCommand command{};
        while (bleController.pollCommand(command)) {
            if (!commandsAllowed || !modes.acceptsEmotions()) {
                ESP_LOGI(TAG, "Dropped BLE emotion/action in %s", RobotModeMachine::name(modes.mode())); continue;
            }
            if (command.type == CharacterCommandType::Emotion && isValidEmotion(command.value)) character.play(static_cast<Emotion>(command.value));
            else if (command.type == CharacterCommandType::Action) {
                if (command.value == BinaryProtocolV1::walkAction) {
                    modes.requestWalk(kWalkActionPlan, kWalkActionArms);
                } else if (command.value == BinaryProtocolV1::walkNoArmsAction) {
                    modes.requestWalk(kWalkActionPlan, kWalkNoArmsArms);
                } else if (isValidCharacterAction(command.value)) {
                    character.play(static_cast<CharacterAction>(command.value));
                }
            }
        }
        if (modes.updatesCharacter()) character.update(millis());
        else if (config.ear_idle_in_walk && modes.mode() == RobotMode::kWalk) ears.update(millis());
        if (modes.mode() == RobotMode::kWalk) {
            const auto walk = service.walk();
            using ArmPhase = WalkArmController::Phase;
            ArmPhase phase = ArmPhase::kStill;
            switch (walk.phase) {
                case Phase::kPush: case Phase::kSwing: case Phase::kLand: phase = ArmPhase::kStepping; break;
                case Phase::kDsp: phase = ArmPhase::kDsp; break;
                default: break;
            }
            if (!walkHeadApplied && walk.head_pitch_deg != 0 && walk.active && phase != ArmPhase::kStill) {
                headPitch.driveExternal(walk.head_pitch_deg);
                walkHeadApplied = true;
                ESP_LOGI(TAG, "walk head pitch %d deg", int(walk.head_pitch_deg));
            }
            if (modes.walkArmStyle() != kWalkNoArmsArms) {
                const auto now = millis();
                if (modes.walkArmStyle() == WalkArmStyle::kHug) {
                    walkArms.updateFixedPose(kHugPose, walk.active && phase != ArmPhase::kStill, now);
                } else {
                    walkArms.update(walk.active, walk.stopping, walk.stance == Leg::kLeft, phase, now);
                }
            }
        }
        if (serviceReady && !service.context(modes.mode(), modes.stage(), modes.owner(), modes.cause(), !character.isBusy()))
            requestFailed = true;
        // Core 0 main loop: 1 tick = 10 ms. BLE/attachment/NFC stay alive.
        vTaskDelay(1);
    }
}
