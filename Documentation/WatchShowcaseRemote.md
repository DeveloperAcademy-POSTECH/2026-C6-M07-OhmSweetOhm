# Showcase HIFI 워치 리모콘 · #111

초기 연동은 `feat/showcaseHIFI`의 `92bd79b`에서 확인했다.
워치 앱 개발 이력(#114)과 연동 이력(#111)을 분리하면서 최신 HIFI
`a9e0d5f`를 기준으로 다시 적용했다.
`feat/#114/watch-showcase-remote`에 워치 타깃·공유 명령·버튼을 두고,
그 위의 `feat/#111/watch-remote-hifi-integration`에는 iPhone 수신·눈·BLE 연동만 둔다.

## 전달 경로

워치 버튼 → WatchConnectivity → 기존 OhmSweetOhm의
EmotionPresentationController → 기존 눈 표현 및 BLE 콜백 → ESP32.
수신기가 별도로 BLE 명령을 중복 전송하지 않는다.
눈 화면이 전면에 있고 통합 BLE 연결이 준비됐을 때만 수락한다.
워치의 ‘요청 수신’은 앱 수신 확인이며 모터 완료 확인이 아니다.
연결이 끊긴 명령은 저장하거나 자동 재전송하지 않는다.

| 버튼 | 기존 명령 종류 | 값 |
| --- | --- | --- |
| 기본 | Emotion | 0 |
| 인사 | Emotion | 1 |
| 기대 | Emotion | 2 (기존 expectation → Happy 매핑) |
| 기쁨 | Emotion | 2 |
| 놀람 | Emotion | 3 |
| 궁금 | Emotion | 4 |
| 실망 | Emotion | 5 |
| 화남 | Emotion | 6 |
| 손 주기 | Action | 10 |
| 어지러움 | Action | 11 |
| 끄덕임 | Action | 12 |
| 춤추기 | Action | 13 |
| 걷기 | Action | 14 (눈은 idle) |

웃으며 눈감기·빠르게 눈감기·천천히 눈감기는 독립 버튼에서 제외했다.
끄덕임은 기존 동작에 포함된 눈 표현을 유지한다.
Action 13의 눈은 기존 happy 표현을 사용한다.
확인한 펌웨어 `6cad140`에는 Dance 13 실행 분기가 없어 펌웨어 지원이 필요하다.
번호를 Happy 2로 바꾸지 않는다.

## 설치와 실행

1. 두 타깃의 Build Settings에 있는 `OSO_COMPANION_BUNDLE_IDENTIFIER`를
   동일한 본인의 기존 OhmSweetOhm 식별자로 설정한다.
2. OhmSweetOhm과 YangpacaRemoteWatch 타깃에 같은 개인 개발팀을 선택한다.
   워치 식별자는 공통 식별자 뒤에 `.watchkitapp`을 붙이며 동반 앱 설정도 공통 값을 쓴다.
3. OhmSweetOhm 스킴으로 페어링된 실제 iPhone에 설치한다.
4. YangpacaRemoteWatch 스킴으로 해당 Apple Watch에 설치한다.
5. iPhone의 기존 눈 화면을 열고 통합 ESP32에 연결한 상태에서 워치 버튼을 누른다.

개인 서명팀과 개인 식별자 변경은 커밋하지 않는다.

## 검증

아래 명령은 실제 프로토콜 인코더로 13개 버튼의 패킷, 번호, 직렬화,
중복·만료·미지원 입력 거절을 확인한다.

```sh
swiftc -module-cache-path /tmp/oso-watch-module-cache \
  OhmSweetOhm/Core/Domain/Emotion.swift \
  OhmSweetOhm/Core/Domain/CharacterAction.swift \
  OhmSweetOhm/Core/Bluetooth/BinaryProtocolV1.swift \
  OhmSweetOhm/Core/Remote/ShowcaseCommand.swift \
  Support/Tests/ShowcaseCommandChecks.swift -o /tmp/oso-showcase-checks
/tmp/oso-showcase-checks
```

2026-11-13: 초기 HIFI 통합 버전은 실제 기기용 빌드 및 양쪽 설치를 완료했다.
사용자가 눈 변화를 확인했다. 최신 HIFI 기반 분리 브랜치는 다시 빌드하며,
이 빌드의 기기 재설치·눈 동작 및 ESP 수신·실제 몸 동작 검증은 별도 확인이 필요하다.
하드웨어 실물이 없어 몸 동작은 검증하지 않았다.
