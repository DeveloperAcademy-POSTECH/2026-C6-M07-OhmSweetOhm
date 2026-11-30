# 양파카 SCN 워치 리모콘

현재 시연 기준은 `feat/SCN`의 ‘양파카’ iPhone 앱과
`YangpacaRemoteWatch`다. 연동은 `a5d7fff`, 실제 BLE 연결 화면 수정은
`b377cb0`에 포함돼 있다. 초기 HIFI 연동은 #111, 워치 앱은 #114, 걷기는 #117에서 관리했다.

## 전달 경로

워치 버튼 → WatchConnectivity → 양파카 앱의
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
2026-11-17 설치한 develop 펌웨어 `d7d87a4`는 Dance 13과 Walk 14를 지원한다.
Dance 13 지원은 `373752e`에서 통합됐다. 기존 번호를 변경하지 않는다.

## 설치와 실행

1. 두 타깃의 Build Settings에 있는 `OSO_COMPANION_BUNDLE_IDENTIFIER`를
   동일한 본인의 ‘양파카’ iPhone 앱 식별자로 설정한다.
2. 양파카와 YangpacaRemoteWatch 타깃에 같은 개인 개발팀을 선택한다.
   워치 식별자는 공통 식별자 뒤에 `.watchkitapp`을 붙이며 동반 앱 설정도 공통 값을 쓴다.
3. ‘양파카’ 스킴으로 페어링된 실제 iPhone에 설치한다.
   현재 저장소의 OhmSweetOhm 스킴도 같은 타깃을 가리킨다. ‘양파카(밤)’은 별도 앱이다.
4. YangpacaRemoteWatch 스킴으로 해당 Apple Watch에 설치한다.
5. iPhone에서 실제 BLE 검색 목록의 ESP32를 선택하고 연결 상태를 확인한다.
6. ‘양파카’ 앱의 눈 화면을 전면에 둔 상태에서 워치 버튼을 누른다.

`com.iri.OhmSweetOhm`처럼 앱 이름과 Bundle Identifier는 다를 수 있다.
워치의 `WKCompanionAppBundleIdentifier`가 iPhone의 `CFBundleIdentifier`와
일치해야 하며, Swift 앱 타입명이나 Xcode 스킴 이름으로 연결 대상을 결정하지 않는다.
`b377cb0` 이전 SHARED_HOME_FLOW의 시연용 ‘연결됨’ 표시는 실제 BLE 연결 확인이 아니었다.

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

## SCN 실물 검증 · 2026-11-17

- ‘양파카’ 스킴의 iPhone·동반 워치 타깃 서명 빌드 성공.
- 최신 BLE 수정 버전의 iPhone 앱 설치·실행 후 실제 ESP 검색 목록에서 기기를 선택했다.
- ESP32-S3에 develop `d7d87a4` 업로드, 기록 해시 검증·부팅 버전·BLE 광고 확인.
- 사용자가 하드웨어를 연결해 워치 버튼에 따른 눈과 몸의 동작이 모두 정상임을 확인했다.
  세부 버튼별 측정 로그나 시간 동기화 수치는 수집하지 않았다.
- 이번 #121은 안내 이름·문서 수정이며 명령 번호, BLE 로직, 서보 시퀀스는 변경하지 않는다.
