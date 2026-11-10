# 하위 제어 펌웨어 변경 및 실물 검증 (2026-11-09)

대상 브랜치: `feat/#97/bipedal-locomotion`. 인계서 §2.1–2.10의 하위 제어 계층에 한정한다.
기존 미커밋 파일은 tilt_rock 로그 5개였으며 수정하거나 병합하지 않았다.
위키의 6관절·발목 고정 설계와 현재 8관절 코드의 차이는 그대로 남겨 두었다.
위키, gait, LowerBodyController.cpp, kinematics, estimation, 관절 제한·영점·부호,
TestConfig.h와 10ms 기본 주기는 수정하지 않았다.

## 변경 파일과 이유

경로는 components/lower_body 기준이다.

| 파일 | 인계서 항목 및 변경 이유 |
|---|---|
| include/leg_actuator/Sts3215Protocol.h (신규) | §2.1/2.2/2.4/2.5, §4: UART와 분리한 패킷 생성·스트림 상태 파서, 에코/잘못된 checksum/누락 ID 처리, 속도 부호·단위 변환 |
| include/leg_actuator/Sts3215Bus.h | §2.1–2.5: 위치 2B·torque SYNC_WRITE, 부분 결과를 반환하는 SYNC_READ, status/µs timeout API |
| src/leg_actuator/Sts3215Bus.cpp | §2.1–2.5: 공용 codec 사용, 비차단 UART와 µs deadline, 유효 상태 데이터 보존, 비상정지 SYNC_WRITE 및 ID별 재시도 |
| include/config/HardwareConfig.h | §2.3: loop_timeout_us 기본값 3000µs. 기존 probe/설정 30ms 유지 |
| include/leg_actuator/JointActuatorGroup.h | §2.1/2.4–2.8: status·raw/환산 속도, 위치 전용 hold, 임시 설정 결과 API |
| src/leg_actuator/JointActuatorGroup.cpp | §2.1/2.2/2.4–2.8: 관절 검증 후 2B 쓰기, SYNC_READ 슬롯별 오류, phase cache, 전체 lock preflight·쓰기 직전/후 확인, reg85/41 임시 설정 |
| include/runtime/LowerBodyRuntime.h | §2.6/2.8/2.10: 정지 상태의 I/O 선택·임시 설정, 기본 OFF 저P 옵션 |
| src/runtime/LowerBodyRuntime.cpp | §2.1/2.4–2.6/2.8/2.10: modern 기본 arm/step, 실측 hold → torque 순서, 저P 시작/stand 완료·disarm 시 원P 복원, 쓰기 실패 Fault |
| include/diagnostics/ControlMeasurement.h | §2.4/2.5: status·속도 raw/rad/s·SYNC_READ 구간 기록 |
| tests/tilt_rock/main/main.cpp | §2.6–2.10: G/H/J, 부팅 H 자동 덤프, legacy 전용 A/S, T 전압 10샘플 간격·명령 t50/t90와 지연, TIMING_META 실제 레지스터 요약 |
| tests/tilt_rock/main/TimingExperiment.cpp | §2.4/2.5: CSV의 status·속도·SYNC_READ 시각 열 |
| tools/analyze_control_timing.py | §2.4/2.5: 신/구 CSV 호환, sync 구간 검증·완료 시각 사용, status 비정상 건수·최고 속도 |
| tests/host_test/test_sts3215_protocol.cpp (신규) | §4: rustypot 요청 벡터, 8관절 위치·torque 패킷, 에코/누락/잘못된 ID/checksum/길이/status 보존·속도 부호 |
| tests/host_test/test_sts3215_bus.cpp (신규) | §4: 실제 버스 소스를 UART fake와 연결, 100Hz에서 3ms/30ms 상한, 부분 응답, 비상정지 fallback |
| tests/host_test/test_joint_actuator.cpp | §4: 새 API fake, modern 검증·raw 보존·lock 오류 무쓰기·읽기값 거부·torque 재시도 |
| tests/host_test/test_lower_body_runtime.cpp | §4: modern/legacy 선택, hold-before-torque, 부분 실패, status와 통신 오류 분리, 저P arm/복원·P 읽기/쓰기 실패 |
| tests/host_test/test_control_timing_analysis.py | §4: 구형 로그와 신형 sync/status/속도 로그 모두 분석 |
| tests/host_test/stubs/driver/uart.h | §4: 실제 버스 소스 테스트에 필요한 UART 선언 |
| tests/host_test/stubs/freertos/semphr.h | §4: 실제 버스 소스 테스트의 mutex 선언 |
| tests/host_test/stubs/esp_err.h | §4: invalid response/no memory 오류 상수 |
| tests/host_test/stubs/esp_rom_sys.h (신규) | §4: 비차단 폴링의 짧은 ROM delay 모의 |
| tests/host_test/CMakeLists.txt | §4: codec·실제 버스 소스 테스트 등록 |
| tests/tilt_rock/README.md | §2.10/§5: 조작 키·I/O/시간/속도/status 의미 및 검증 안내 |
| tests/tilt_rock/LOWER_LEVEL_VALIDATION.md (신규) | §5/§6: 사용자 실물 절차·변경 파일·검증 결과·미확인 항목 |

## 자동 검증

- Host C++17: CMake 빌드 및 CTest **16/16 통과**. 기존 테스트와 신규 codec·버스 테스트 포함.
- ESP32-S3 / ESP-IDF `v6.1-dev-4506-g88add2513f`: tilt_rock `idf.py build` **통과**.
- `test_control_timing_analysis.py`: 실제 TimingExperiment dump와 신/구 CSV fixture를 모두 검사.
- 빌드는 하드웨어 접근 없이 수행했다. 플래시·모터 구동·실제 EEPROM/레지스터 쓰기는 실행하지 않았다.

재현 명령(lower_body에서):

```sh
cmake -S tests/host_test -B /tmp/yangpaca-host
cmake --build /tmp/yangpaca-host -j4
ctest --test-dir /tmp/yangpaca-host --output-on-failure
```

tilt_rock 디렉터리에서 `source ~/esp/esp-idf/export.sh` 후 `idf.py build`.

## 사용자 실물 검증 — 다리를 매단 상태

1. 부팅 시 자동 `H` 덤프를 저장한다. FW/서보 버전, phase, lock, reg41/85/86 기준선을 남긴다.
2. `o` → `s` 후 `J`로 **legacy**인지 출력 확인, `T` 1회. 같은 lift/rise/fall로 기존
   knee dead 약 100ms, t50 약 230ms를 재현하는지 확인한다.
3. `J`로 **modern** → `T`. 가속 상한이 같으면 추종은 비슷하고 읽기 시간은 줄어드는지 `p`로 비교한다.
   SYNC_READ 미지원/지연으로 invalid가 생기면 `H`와 로그를 보존하고 원인을 확인한다.
4. `G`로 reg85=254를 시도한다. **모든 관절의 lock=1, r85=254**, reg41 재적용 전/후를 확인한다.
   r85=50이 남거나 G ABORT/READ_ERROR가 나오면 여기서 중단하고 관절별 H 결과를 기록한다.
5. `T`(lift 8°, rise/fall 150/150ms)를 실행한다. dead/t50/t90/명령 기준 지연·peak·전압 최저값을 기록한다.
   **전압이 7.0V 미만이면 즉시 Space로 중단**한다. 전압은 10샘플마다 읽으므로 순간 저전압을
   모두 포착하지 못한다. 이 최저값을 보호 장치나 연속 감시로 간주하지 않는다.
6. `7` + `f`로 캡처 → Space → `9`로 로그를 저장한다. 같은 분석기로 이전 캡처와 비교한다.
7. **전원을 완전히 차단**하고 다시 부팅한다. `H` 또는 `U`로 reg85가 기존 50으로 돌아왔는지 확인한다.
   돌아오지 않으면 비영구 설정 가정이 틀린 것이므로 추가 G 시험을 멈추고 보고한다.
8. 선택 시험: 재부팅 후 G 첫 선택은 254다. **G를 두 번 눌러 254 → 0**으로 선택한 뒤 5–6을 반복한다.

기록: 관절별 r85/r41/lock, T dead/t50/t90/command t50/t90/delay/peak/최저 전압,
캡처 MAE·최대 오차·최고 속도, invalid/read failure·status≠0 횟수, loop core/read 시간.
`reg85_set`은 마지막 **시도값**이며 부분 실패 시 모든 서보에 적용됐다는 뜻이 아니다.

## 남은 제약과 위험

- SYNC_READ의 실제 서보 응답·어댑터 에코·전체 3ms 상한은 실물 미검증이다. 상한을 초과한 응답은
  누락으로 처리한다. legacy는 관절별 3ms이므로 전부 누락 시 한 루프가 약 24ms 이상 걸릴 수 있다.
- reg85는 제조사 표에서 출하 설정으로 분류된다. 이 개체에서 lock=1 쓰기가 수락되는지와
  전원 차단 후 원복 여부를 아직 확인하지 않았다. 소프트웨어는 lock=0을 쓰지 않는다.
- 높은 가속의 전류·전압·기어 부하는 실물에서 판정해야 한다. 저P 기본값은 OFF다.
- status≠0을 데이터와 분리해 기록하며 별도 자동 보호 정책을 추가하지 않았다. status 경고는
  정상적인 통신과 동시에 발생할 수 있으므로 실물 로그에서 확인한다.
- SYNC_READ 시각은 전체 응답 구간이며 동시 표본이 아니다. 속도 환산은 읽은 phase bit2를 사용한다.
  phase 읽기가 실패하면 raw는 보존하고 rad/s는 NaN으로 남긴다.
- torque 패킷 전송 완료는 실제 모터 상태를 확인하는 ACK가 아니다. 비상정지 fallback 후에도
  첫 쓰기 실패는 오류로 남긴다.
- 선행 진단/계획 문서는 Downloads에서 찾지 못해 제공된 인계서의 내용만 사용했다.

속도 단위·lock/출하 레지스터 설명 출처:
[FEETECH STS 메모리 표](https://ftservo.github.io/ftservo-wiki/reference/parameter/memory-sts/).
