# TILT mk.2 — wheel_base

ESP32-S3에서 STS3215 다리 관절 8개와 TB6612FNG의 DC 모터 2개를 함께
제어하는 테스트 펌웨어다. 보행은 하지 않는다. HOME 또는 STAND를 기준으로
몸통의 sagittal `x/z` 위치와 양쪽 hip pitch를 조절하며, knee/ankle IK가 발
접촉점 위치를 맞춘다. 발바닥 각도는 구속하지 않는다.

## 기본 배선

최종 캐리어 보드와 충돌하면
`include/config/HardwareConfig.h`에서
GPIO를 변경한다.

| ESP32-S3 | TB6612FNG | 역할 |
|---|---|---|
| GPIO1  | PWMA | 왼쪽 모터 MCPWM |
| GPIO12 | AIN1 | 왼쪽 방향 1 |
| GPIO11 | AIN2 | 왼쪽 방향 2 |
| GPIO 2 | PWMB | 오른쪽 모터 MCPWM |
| GPIO13 | BIN1 | 오른쪽 방향 1 |
| GPIO14 | BIN2 | 오른쪽 방향 2 |
| GPIO21 | STBY | 소프트웨어 enable / 긴급정지 |
| 3.3V | VCC | 드라이버 로직 전원 |
| GND | GND | ESP32·TB6612·모터 전원 공통 GND |
| 외부 모터 전원 + | VM | 모터 정격 전압에 맞는 전원 |

이 배치는 현재 사용 중인 GPIO4/5/6/7/8/9/10/15/16/17/18, native USB의
GPIO19/20, ESP32-S3 부트 스트래핑 핀 및 flash/PSRAM 핀 범위를 피한다.

STS3215는 UART1 GPIO17(TX), GPIO18(RX), 1 Mbps를 사용한다. 모터 전원을
ESP32의 3.3V에서 공급하지 않는다.

## 키 조작

| 키 | 동작 |
|---|---|
| 방향키 위 / 아래 | 전진 / 후진 |
| 방향키 왼쪽 / 오른쪽 | 제자리 좌회전 / 우회전 |
| `+` / `-` | 오른쪽 기준 듀티 10%p 증감 (10~100%) |
| `1` / `2` | 왼쪽 듀티 보정량 −/+1%p (fine) |
| `3` / `4` | 왼쪽 듀티 보정량 −/+10%p (rough) |
| `x` | 가감속 제한을 적용해 정지 |
| `o` | 현재 관절 위치에서 arm |
| `h` / `s` | HOME / STAND 이동 후 IK 기준 캡처 |
| `i` / `k` | 몸통 위 / 아래 2 mm |
| `j` / `l` | 몸통 뒤 / 앞 2 mm |
| `q` / `e` | 양쪽 hip pitch −/+ 0.5° |
| `r` | 현재 HOME/STAND 기준 몸통 목표로 복귀 |
| `p` | 상태·보정량·config에 기록할 값 출력 |
| `Space` | 모터 STBY LOW 및 서보 토크 OFF 긴급정지 |

방향키 명령은 터미널이 key-up 이벤트를 보내지 않으므로 다른 방향키, `x`,
또는 `Space`를 누를 때까지 유지된다. 정상 정지는 jerk/가속도 제한을 적용하고,
긴급정지만 즉시 출력을 차단한다.

HOME은 다리가 거의 완전히 펴지는 특이점이다. HOME 기준 IK는 지원하지만
일부 이동 방향은 기구학적으로 불가능하므로 매달린 상태에서 작은 명령부터
시험한다. 도달 불가능하거나 관절 제한을 넘는 명령은 취소되고 마지막 정상
명령을 유지한다.

## 바퀴 캘리브레이션

공용 `include/config/WheelConfig.h`에서 왼쪽 듀티 보정량과 좌우 회전 방향을
설정한다. GPIO 배선은 `include/config/HardwareConfig.h`에서 관리한다.

```cpp
inline constexpr int kLeftDutyTrimPp = 0;
inline constexpr int kLeftDirectionSign = +1;
inline constexpr int kRightDirectionSign = +1;
```

방향 부호는 `+1`이면 기본 방향, `-1`이면 H-bridge 방향 반전이다. 좌우 모두
양수 주행 명령이 로봇 기준 전진이 되도록 맞춘다. 부호에는 `+1` 또는 `-1`만
허용한다. 기존 `kWheelLeftInverted` / `kWheelRightInverted`는 이 설정으로 대체했다.

오른쪽은 기준 듀티를 그대로 사용하고, 왼쪽 듀티의 크기에만 보정량을 더한다.
보정량은 비율이 아닌 **퍼센트포인트(%p)** 단위이며 전진·후진·제자리 회전에
동일하게 적용한다. 기준 50%, 보정 −3%p라면 전진 목표는 왼쪽 +47% / 오른쪽
+50%, 후진 목표는 −47% / −50%다. 이 값은 회전수(RPM)가 아닌 PWM 듀티다.

1. 방향 부호를 확인한 뒤 `o`, `s`로 주행 가능한 자세에 도달한다.
2. `+/-`로 자주 사용하는 기준 출력을 정하고, 방향키 위로 직진 명령을 내린다.
3. `3/4`로 왼쪽 출력을 10%p씩 크게 조절하고, `1/2`로 1%p씩 미세 조절한다.
   왼쪽이 빠르면 보정량을 줄이고, 느리면 늘린다. 오른쪽 목표 듀티는 유지된다.
4. `p`로 기준 듀티, 왼쪽 보정량, 좌우 목표/램프 출력과 config 값을 확인한다.
5. `x`로 정지한 뒤 출력된 `kLeftDutyTrimPp` 값을 `WheelConfig.h`에 기록하고
   다시 빌드·플래시한다. 키보드 보정값은 RAM에만 있어 재부팅하면 헤더 값으로
   돌아간다. 자동 저장은 하지 않는다.

보정 중에도 기존 가속도·jerk 제한이 적용되므로 출력이 안정된 뒤 비교한다.
왼쪽 목표가 0~100%를 벗어나는 보정 키 입력이나 기준 듀티 변경은 거절하며,
기존 값을 유지한다. 출력 상한에 걸려 왼쪽을 더 올릴 수 없다면 기준 듀티를
낮춘다. `x`는 보정량과 관계없이 양쪽 목표를 0으로 설정해 감속 정지하고,
`Space`는 즉시 출력을 차단한다. 정지 중 보정 키만 누르면 모터가 출발하지 않는다.

부팅 시 기준 듀티는 기본 30%다. 저장한 보정량으로 왼쪽 출력이 범위를 벗어나면
기준 듀티를 유효한 가장 가까운 값으로 조정하며, 로드된 값은 부팅 로그에 표시한다.
유효한 기준 듀티(10~100%)가 전혀 없는 설정은 컴파일 시 거절한다.

이 보정은 시험한 출력·하중에서 좌우 편차를 줄이는 용도다. 단일 보정값으로
모든 출력·하중에서 같은 RPM을 보장하지는 않는다.

## 실행 순서

1. 바퀴를 바닥에서 띄우고 모터 전원을 끈 채 부팅한다.
2. 모든 STS3215의 ping과 startup torque OFF를 확인한다.
3. `o`로 arm한다.
4. `s`로 STAND에 도달한 뒤 `i/k/j/l/q/e`를 작은 범위에서 확인한다.
5. 모터 전원을 켜고 방향키를 짧게 시험한다. 방향이 반대라면 모터 선을
   바꾸거나 `WheelConfig.h`의 `kLeftDirectionSign` / `kRightDirectionSign`을 변경한다.
6. `x`의 감속 정지와 `Space`의 즉시 긴급정지를 확인한 뒤 바닥 시험을 한다.

## 빌드

현재 빌드 캐시와 동일한 ESP-IDF 6.1 환경을 사용한다. 아래 `cd`는 팀 레포
루트를 기준으로 한다. ESP32-S3 타깃은 프로젝트 CMake에서 지정한다.

```bash
source /Users/jae/esp/esp-idf/export.sh
cd "Firmware/IntegratedFirmware/components/lower_body/tests/wheel_base"
idf.py build
idf.py -p /dev/cu.usbmodemXXXX flash monitor
```
