# tilt_rock CSV replay in MuJoCo with BAM

양산 펌웨어와 별도로 Mac에서 실행한다. 기존 Yangpaca 씬을 불러와 하체의 Hip Roll,
Hip Pitch, Knee Pitch, Ankle Pitch 좌우 8개를 토크 모터로 변환한 뒤 BAM의
`feetech_sts3215_7_4V` / `m6`로 구동한다. 변환은 임시 XML에서 이뤄진다.
공용 MJCF의 상체 액추에이터와 바닥 접촉 형상을 사용한다. CAD에서 겹치는
충돌 메시가 자세를 밀어내는 것을 막기 위해, 재생용 씬은 링크 간 충돌을 제외한다.
발과 몸통의 바닥 접촉은 계산한다.
[BAM의 STS3215 MuJoCo CPU 가이드](https://bam.readthedocs.io/en/stable/usage/mujoco_cpu.html?motor=feetech_sts3215_7_4V)

## 설치와 실행

이 README가 있는 `tilt_rock/sim`에서 실행한다. `python3.12`와 PyPI 패키지를 사용한다.

```sh
python3.12 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python run.py --check-model
```

1. 실물의 ESP-IDF Monitor 출력을 파일로 저장한다. `o` → `s`로 `STANDING`에 도달한 뒤,
   `c`를 눌러 CSV 헤더와 정지 구간을 포함해 캡처한다. 엔코더 비교에는 `readback=on`이 필요하다.
2. `f`로 몇 스텝 움직이고 `x`로 정지한 뒤 `c`를 눌러 CSV 출력을 끈다.
   한 번의 연속 캡처를 입력으로 사용한다. 같은 파일에 섞인 `EVT`와 일반 출력은 건너뛴다.
3. 캡처 파일 경로를 넘겨 재생한다.

```sh
.venv/bin/python run.py --replay /path/to/monitor.log --output results/450ms_8deg.csv
.venv/bin/python .venv/bin/mjpython run.py --replay /path/to/monitor.log --viewer
```

기본 씬은 저장소의 `Firmware/Simulation/Yangpaca`다. 다른 Yangpaca 모델은
`--model-dir`로 지정할 수 있다. `--output`을 생략하면 `results/replay.csv`에 저장한다.

## 비교 기준

- 입력의 최종 목표각 `cmd_*`를 다음 CSV 시각까지 유지한다. 펌웨어는 통상 10ms마다 목표를
  보낸다. 시뮬레이터는 그 사이 2ms마다 BAM을 갱신하고 물리를 진행한다. CSV 시각이 2ms
  격자에 맞지 않으면 다음 물리 스텝에 맞춰 샘플링한다.
- 첫 샘플의 실측 관절각과 몸통 roll/pitch를 펌웨어 좌표계 기준으로 맞춰 초기화한다. 빠진 엔코더각은 같은 샘플의
  명령각을 사용한다. 최저 발 패드를 바닥에 맞추며 초기 속도는 0으로 둔다.
- 결과의 원래 `cmd_*`, `meas_*`, `roll`, `pitch` 옆에 `sim_*`를 기록한다. 관절각과
  roll/pitch는 도, `sim_normal_L_N`·`sim_normal_R_N`은 각 발 패드와 바닥 접촉의
  법선력 합이다. 터미널에는 관절별 실측 대비 평균 절대 오차와 시뮬레이션의
  20°·35° 기울기 초과 시점이 표시된다.
- 재생은 기록된 명령과 토크 해제 시점을 따른다. 시뮬레이션 기울기 초과는 비교 지표로
  기록한다. BAM의 7.4V 프리셋을 사용하며, 실물의 레지스터별 가속도 동작과 부하 응답은
  재생 결과로 대조해야 한다.
