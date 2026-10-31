## 🛠 Development Setup

### 개발 환경

- macOS 및 Xcode
- iOS 26.0 이상 iPhone — 현재 앱 타깃 설정 기준
- ESP32 — 기기 연결 및 감정 전달 기능 확인 시 필요

### 프로젝트 실행

앱은 가로 눈 화면으로 바로 시작합니다.

- 로컬 감정 반응, 음성 인식, 시선 추적과 손동작·흔들기 반응을 제공합니다.
- 눈 화면에서 전사문, 소리 설정과 ESP32 연결 관리를 엽니다.
- ESP32가 연결되어 있으면 표시 중인 감정을 전송하고, NFC 당근 이벤트에는 행복한 눈과 감정 소리로 반응합니다.
- iPhone은 양쪽 가로 방향을 지원하며 iPad는 회전과 Split View를 지원합니다.
- 세로 농장 홈, 파종·수확·건조·건초 보관·먹이기, 포만감, 쓰다듬기와 돌봄 알림은 제거되었습니다.

### Apple Intelligence 문맥 반응 실험

눈 화면의 **문맥 비교**에서 로컬 규칙과 Apple AI를 전환해 문맥 판단을 비교할 수 있습니다.
Apple AI는 지원 기기에서 Apple Intelligence와 한국어 모델이 준비되어 있어야 합니다.
자세한 사용법·실제 모델 예문 결과·검증 범위는 [문맥 반응 실험 문서](Documentation/AppleIntelligenceExperiment.md)를 참고하세요.

## 🔐 개발용 서명 및 Bundle Identifier

실제 기기에서 실행할 때는 각자 본인의 Apple 개발팀과 개인별 Bundle Identifier를 사용합니다.

1. Xcode의 **Settings → Accounts**에서 본인의 Apple 계정으로 로그인합니다.
2. 각 타깃의 **Signing & Capabilities**에서 **Automatically manage signing**을 켜고, **Team**을 본인의 개발팀으로 선택합니다.
3. 아래 표에 따라 **Bundle Identifier**를 설정합니다. 현재 사용하는 OhmSweetOhm 앱 타깃에 설정합니다.

| 팀원 | OhmSweetOhm |
|------|------------|
| Bino | `com.bino.ohmsweetohm` |
| Chaem | `com.cheam.ohmsweetohm` |
| Neeko | `com.neeko.ohmsweetohm` |
| Iri | `com.iri.ohmsweetohm` |
| Kaya | `com.kaya.ohmsweetohm` |
| Vince | `com.vince.ohmsweetohm` |

4. 연결된 iPhone을 실행 대상으로 선택하고 실행합니다.
5. 기능 사용 시 Bluetooth, 카메라, 마이크, 음성 인식 권한을 허용합니다.
6. 가로 눈 화면에서 상호작용과 하단 BLE 연결 버튼을 확인합니다.

> 개인 Team 및 Bundle Identifier 변경은 커밋에서 제외합니다. 같은 프로젝트 파일에 공통 설정 변경이 있다면 해당 변경은 포함합니다.

------|------|
| `apiKey` | Gemini API 인증 키 |
| `model` | 감정 판단에 사용할 모델 |

환경 변수 `GEMINI_API_KEY`, `GEMINI_MODEL`로도 설정할 수 있습니다.

`GEMINI_API_KEY`가 설정되어 있으면 환경 변수 설정을 우선 사용합니다.

> `GeminiConfig.local.json`은 Git 추적에서 제외됩니다. 실제 API 키를 코드, README, PR에 포함하지 않습니다.

---

## 🌿 Branch Strategy

본 프로젝트는 `main`과 `develop`을 중심으로 기능별 브랜치를 생성하여 개발합니다.

- `main`: 안정화된 최종 버전
- `develop`: 기능 개발 및 통합 브랜치
- 작업 브랜치: 개별 기능 개발, 버그 수정 및 유지보수

### 브랜치 구조

```text
main
 └── develop
      ├── feat/#12/hand-tracking
      ├── fix/#18/bluetooth-connection
      └── docs/#25/update-readme
```

### 브랜치 네이밍 규칙

```text
타입/#이슈번호/작업내용
```

- 작업 내용은 영문 소문자로 작성합니다.
- 단어가 두 개 이상이면 하이픈(`-`)으로 구분합니다.
- 작업에 해당하는 GitHub Issue 번호를 사용합니다.
- 모든 작업 브랜치는 `develop`에서 생성합니다.

| 타입 | 용도 |
|------|------|
| `feat` | 새로운 기능 개발 |
| `fix` | 버그 수정 |
| `refactor` | 코드 구조 개선 |
| `docs` | 문서 수정 |
| `chore` | 설정, 테스트 등 유지보수 |

### 작업 흐름

```text
Issue 생성 또는 확인
        ↓
develop에서 작업 브랜치 생성
        ↓
기능 개발 및 Commit
        ↓
GitHub에 Push
        ↓
develop 대상 Pull Request 생성
        ↓
이리(Iri) 리뷰 및 승인
        ↓
develop Merge
        ↓
작업 브랜치 삭제
```

- 모든 작업은 관련 Issue를 기반으로 진행합니다.
- 작업 완료 후 `develop`을 대상으로 PR을 생성합니다.
- 이리(Iri)의 리뷰 및 승인을 받은 후 병합합니다.
- 병합이 완료된 작업 브랜치는 삭제합니다.
- `main`은 안정화된 버전을 반영할 때만 업데이트합니다.

---

## 🔀 PR Convention

PR은 작업 내용을 팀원에게 공유하고, 코드를 검토한 뒤 병합하기 위해 생성합니다.

### PR 제목

```text
[타입] #이슈번호 작업 내용
```

예시:

```text
[Feat] #12 손 추적 기능 구현
[Fix] #18 Bluetooth 연결 오류 수정
[Docs] #25 README 개발 환경 및 협업 규칙 정리
```

### PR 작성 규칙

저장소의 PR 템플릿에 맞춰 다음 내용을 작성합니다.

| 항목 | 작성 내용 |
|------|-----------|
| **Issue** | 관련 이슈 연결 (예: `Closes #25`) |
| **Summary** | 작업 목적과 전체 변경 내용 요약 |
| **What** | 추가·수정·삭제한 주요 내용 |
| **Test** | 실제로 확인한 빌드 및 동작 결과 |
| **Screenshot** | UI 변경 시 화면 이미지 첨부 |

- 변경 사항을 명확하고 간결하게 작성합니다.
- 테스트하지 못한 항목은 체크하지 않습니다.
- 테스트하지 못한 이유나 확인이 필요한 사항을 작성합니다.
- UI 변경 사항이 있다면 스크린샷을 첨부합니다.

### 리뷰 및 병합 규칙

1. 작업 브랜치에서 `develop`을 대상으로 PR을 생성합니다.
2. PR 생성 시 **이리(Iri)**를 리뷰어로 지정합니다.
3. 리뷰에서 요청된 수정 사항을 반영합니다.
4. 수정 완료 후 다시 리뷰를 요청합니다.
5. **이리(Iri)의 승인 후 `develop`에 병합합니다.**
6. 병합 완료 후 작업 브랜치를 삭제합니다.

```text
작업 브랜치
    ↓
Pull Request
    ↓
이리(Iri) 리뷰 및 승인
    ↓
develop Merge
```

---

## 📂 Project Structure

현재 앱의 주요 코드는 `OhmSweetOhm/`에 있으며, ESP32 펌웨어는 `Firmware/`에서 관리합니다.

```text
OhmSweetOhm/
├── OhmSweetOhmApp.swift       # 앱 시작 및 공통 객체 구성
├── ContentView.swift          # 눈 화면 및 NFC 이벤트 연결
├── Core/
│   ├── Bluetooth/             # ESP32 연결 및 통신 프로토콜
│   ├── Connection/            # 공통 ESP32 연결 화면
│   ├── Splash/                # 앱 시작 화면
│   ├── DesignSystem/          # 공통 색상
│   ├── Domain/                # 감정 종류 정의
│   ├── Orientation/           # 화면 회전 관리
│   ├── Permissions/           # 권한 관련 UI
│   └── Storage/               # 앱 설정 저장
├── attachedMode/             # 부착 모드: 눈 애니메이션 및 상호작용
│   └── Eyes/
│       ├── Models/
│       │   ├── Eyes/          # 눈 모양·표정·시선 애니메이션
│       │   ├── Speech/        # 음성 인식·감정 판단·경청 규칙
│       │   ├── Interaction/   # 카메라·센서·제스처·반응 연결
│       │   ├── Audio/         # 감정·Idle 소리 재생
│       │   └── Legacy/        # 이전 규칙 (GreetingRule 키워드 판별은 사용 중)
│       ├── Shapes/            # 눈 모양 정의
│       └── Views/             # 눈 화면 및 상호작용 UI
├── detachedMode/             # 분리 모드: 현재 빈 폴더
└── Assets.xcassets/           # 이미지 및 색상 리소스

Firmware/
├── BLEIntegration/            # BLE 연동용 펌웨어
└── CharacterMotion/           # 캐릭터 동작 제어 펌웨어

Support/
├── Configuration/             # 개발 설정 예제
├── Audio/                     # 오디오 관련 자료
└── Tests/                     # 검증 코드 및 실행 안내

.github/
├── ISSUE_TEMPLATE/            # 이슈 작성 템플릿
└── PULL_REQUEST_TEMPLATE.md   # PR 작성 템플릿
```

---

## ⚙️ Tech Stack

| 구분 | 기술 | 사용 목적 |
|------|------|-----------|
| 언어 | Swift | iOS 앱 개발 |
| UI | SwiftUI | 연결 화면 및 눈 표정 UI |
| 상태 관리 | Combine | 상태 변경 전달 |
| Bluetooth | CoreBluetooth | ESP32와 BLE 통신 |
| 손 추적 | Vision, AVFoundation | 카메라 입력 및 손동작 인식 |
| 음성 인식 | Speech, AVFoundation | 사용자 발화 인식 |
| 움직임 감지 | CoreMotion | 기기 움직임 및 흔들림 감지 |
| 오디오 | AVFoundation | 감정별 소리 재생 |
| 하드웨어 | ESP32-S3 | 캐릭터 기기 제어 |
| 펌웨어 | C++, Arduino, PlatformIO | BLE 통신 및 캐릭터 동작 구현 |
