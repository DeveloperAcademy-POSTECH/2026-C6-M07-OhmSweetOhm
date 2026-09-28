// #include <ESP32Servo.h>

// Servo earServo;

// const int earPin = 9;
// const int earDefaultAngle = 30;
// const int earHappyAngle = 90;

// int currentAngle = earDefaultAngle;
// unsigned long lastMoveTime = 0;                 // 마지막으로 서보를 움직였던 시간이 언제였는지 기억해두는 변수

// void moveEarSmoothly(int targetAngle);          // 함수 미리 선언

// void setup() {
//     earServo.attach(earPin);
//     earServo.write(currentAngle);
// }

// void loop() {
//     bool ownerDetected = true;

//     if (ownerDetected) {
//         moveEarSmoothly(earHappyAngle);
//     } else {
//         moveEarSmoothly(earDefaultAngle);
//     }
// }

// void moveEarSmoothly(int targetAngle) {
//     // 15ms마다 1도씩 움직여 자연스럽게 보이도록 함
//     if (millis() - lastMoveTime < 15) return;   // millis(): 프로그램이 시작된 후 몇 ms가 지났는지 알려줌
//     lastMoveTime = millis();

//     if (currentAngle < targetAngle) {
//         currentAngle++;
//     } else if (currentAngle > targetAngle) {
//         currentAngle--;
//     }

//     earServo.write(currentAngle);
// }