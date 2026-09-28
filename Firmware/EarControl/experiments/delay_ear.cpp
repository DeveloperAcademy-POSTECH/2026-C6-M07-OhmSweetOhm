// #include <Arduino.h>
// #include <ESP32Servo.h>

// #include <BLEDevice.h>
// #include <BLEUtils.h>
// #include <BLEServer.h>

// #define SERVO_GPIO 4
// #define SERVO_MIN_US 500
// #define SERVO_MAX_US 2400


// static const char *DEVICE_NAME = "OhmServo";

// static const char *SERVICE_UUID =
//     "12345678-1234-1234-1234-1234567890AB";

// static const char *ANGLE_CHARACTERISTIC_UUID =
//     "12345678-1234-1234-1234-1234567890AC";

// Servo servo;
// BLECharacteristic *angleCharacteristic;

// volatile bool shouldPlayWelcomeGesture = false;

// void setServoAngle(uint8_t angle) {
//     if (angle > 180) {
//         angle = 180;
//     }

//     servo.write(angle);

//     Serial.printf(
//         "Servo angle: %d degrees\n",
//         angle
//     );
// }

// void happyEarGesture() {
//     setServoAngle(50);
//     delay(200);
    
//     setServoAngle(90);
//     delay(200);

//     setServoAngle(50);
//     delay(200);
    
//     setServoAngle(90);
// }

// class AngleCallbacks : public BLECharacteristicCallbacks {
//     void onWrite(BLECharacteristic *characteristic) override {
//         std::string value = characteristic->getValue();

//         // iPhone에서 UInt8 하나를 전송해야 함
//         if (value.size() != 1) {
//             Serial.println("Invalid angle data");
//             return;
//         }

//         uint8_t angle = static_cast<uint8_t>(value[0]);

//         if (angle > 180) {
//             Serial.println("Angle must be 0...180");
//             return;
//         }

//         setServoAngle(angle);
//     }
// };

// class ServerCallbacks : public BLEServerCallbacks {
//     void onConnect(BLEServer *server) override {
//         shouldPlayWelcomeGesture = true;
//         Serial.println("iPhone connected");
//     }

//     void onDisconnect(BLEServer *server) override {
//         Serial.println("iPhone disconnected");

//         delay(300);
//         BLEDevice::startAdvertising();

//         Serial.println("Advertising restarted");
//     }
// };

// void setup() {
//     Serial.begin(115200);
//     delay(500);

//     // GPIO4에서 50Hz 서보 PWM 출력
//     servo.setPeriodHertz(50);
//     servo.attach(
//         SERVO_GPIO,
//         SERVO_MIN_US,
//         SERVO_MAX_US
//     );

//     setServoAngle(30);

//     BLEDevice::init(DEVICE_NAME);

//     BLEServer *server = BLEDevice::createServer();
//     server->setCallbacks(new ServerCallbacks());

//     BLEService *service = server->createService(SERVICE_UUID);

//     angleCharacteristic = service->createCharacteristic(
//         ANGLE_CHARACTERISTIC_UUID,
//         BLECharacteristic::PROPERTY_WRITE |
//         BLECharacteristic::PROPERTY_WRITE_NR
//     );

//     angleCharacteristic->setCallbacks(
//         new AngleCallbacks()
//     );

//     service->start();

//     BLEAdvertising *advertising =
//         BLEDevice::getAdvertising();

//     advertising->addServiceUUID(SERVICE_UUID);
//     advertising->setScanResponse(true);
//     advertising->start();

//     Serial.println("Advertising as OhmServo");
// }

// void loop() {
//     if (shouldPlayWelcomeGesture) {
//         shouldPlayWelcomeGesture = false;
//         happyEarGesture();
//     }

//     delay(10);
// }
