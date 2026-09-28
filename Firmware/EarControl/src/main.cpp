#include <Arduino.h>
#include <ESP32Servo.h>

#include <BLEDevice.h>
#include <BLEUtils.h>
#include <BLEServer.h>

#define SERVO_GPIO 4
#define SERVO_MIN_US 500
#define SERVO_MAX_US 2400

static const char *DEVICE_NAME = "OhmServo";

static const char *SERVICE_UUID =
    "12345678-1234-1234-1234-1234567890AB";

static const char *ANGLE_CHARACTERISTIC_UUID =
    "12345678-1234-1234-1234-1234567890AC";

static constexpr uint8_t DELAY_GESTURE_COMMAND = 181;
static constexpr uint8_t NON_BLOCKING_GESTURE_COMMAND = 182;

Servo servo;
BLECharacteristic *angleCharacteristic;

volatile bool shouldPlayDelayGesture = false;
volatile bool shouldPlayWelcomeGesture = false;

const uint8_t welcomeAngles[] = {50, 90, 50, 90};
const size_t welcomeAngleCount =
    sizeof(welcomeAngles) / sizeof(welcomeAngles[0]);
const unsigned long servoMoveInterval = 15;

uint8_t currentAngle = 90;
uint8_t targetAngle = 90;
size_t nextWelcomeAngleIndex = 0;
bool isWelcomeGesturePlaying = false;
unsigned long lastServoMoveTime = 0;

void setServoAngle(uint8_t angle) {
    if (angle > 180) {
        angle = 180;
    }

    servo.write(angle);
    currentAngle = angle;
    targetAngle = angle;
    isWelcomeGesturePlaying = false;

    Serial.printf(
        "Servo angle: %d degrees\n",
        angle
    );
}

void playDelayGesture() {
    Serial.println("Playing delay() gesture");

    setServoAngle(50);
    delay(200);

    setServoAngle(90);
    delay(200);

    setServoAngle(50);
    delay(200);

    setServoAngle(90);
}

void startWelcomeGesture() {
    Serial.println("Starting non-blocking gesture");

    nextWelcomeAngleIndex = 0;
    isWelcomeGesturePlaying = true;
    targetAngle = welcomeAngles[nextWelcomeAngleIndex++];
}

void updateEarMotion() {
    if (!isWelcomeGesturePlaying) {
        return;
    }

    unsigned long now = millis();
    if (now - lastServoMoveTime < servoMoveInterval) {
        return;
    }

    lastServoMoveTime = now;

    if (currentAngle < targetAngle) {
        currentAngle++;
        servo.write(currentAngle);
    } else if (currentAngle > targetAngle) {
        currentAngle--;
        servo.write(currentAngle);
    }

    if (currentAngle != targetAngle) {
        return;
    }

    if (nextWelcomeAngleIndex < welcomeAngleCount) {
        targetAngle = welcomeAngles[nextWelcomeAngleIndex++];
    } else {
        isWelcomeGesturePlaying = false;
        Serial.println("Non-blocking gesture complete");
    }
}

class AngleCallbacks : public BLECharacteristicCallbacks {
    void onWrite(BLECharacteristic *characteristic) override {
        std::string value = characteristic->getValue();

        // iPhone에서 UInt8 하나를 전송해야 함
        if (value.size() != 1) {
            Serial.println("Invalid angle data");
            return;
        }

        uint8_t command = static_cast<uint8_t>(value[0]);

        if (command == DELAY_GESTURE_COMMAND) {
            shouldPlayDelayGesture = true;
            return;
        }

        if (command == NON_BLOCKING_GESTURE_COMMAND) {
            shouldPlayWelcomeGesture = true;
            return;
        }

        if (command > 180) {
            Serial.println("Unknown servo command");
            return;
        }

        setServoAngle(command);
    }
};

class ServerCallbacks : public BLEServerCallbacks {
    void onConnect(BLEServer *server) override {
        Serial.println("iPhone connected");
    }

    void onDisconnect(BLEServer *server) override {
        Serial.println("iPhone disconnected");

        delay(300);
        BLEDevice::startAdvertising();

        Serial.println("Advertising restarted");
    }
};

void setup() {
    Serial.begin(115200);
    delay(500);

    // GPIO4에서 50Hz 서보 PWM 출력
    servo.setPeriodHertz(50);
    servo.attach(
        SERVO_GPIO,
        SERVO_MIN_US,
        SERVO_MAX_US
    );

    setServoAngle(90);

    BLEDevice::init(DEVICE_NAME);

    BLEServer *server = BLEDevice::createServer();
    server->setCallbacks(new ServerCallbacks());

    BLEService *service = server->createService(SERVICE_UUID);

    angleCharacteristic = service->createCharacteristic(
        ANGLE_CHARACTERISTIC_UUID,
        BLECharacteristic::PROPERTY_WRITE |
        BLECharacteristic::PROPERTY_WRITE_NR
    );

    angleCharacteristic->setCallbacks(
        new AngleCallbacks()
    );

    service->start();

    BLEAdvertising *advertising =
        BLEDevice::getAdvertising();

    advertising->addServiceUUID(SERVICE_UUID);
    advertising->setScanResponse(true);
    advertising->start();

    Serial.println("Advertising as OhmServo");
}

void loop() {
    if (shouldPlayDelayGesture) {
        shouldPlayDelayGesture = false;
        playDelayGesture();
    }

    if (shouldPlayWelcomeGesture) {
        shouldPlayWelcomeGesture = false;
        startWelcomeGesture();
    }

    updateEarMotion();
    delay(1);
}
