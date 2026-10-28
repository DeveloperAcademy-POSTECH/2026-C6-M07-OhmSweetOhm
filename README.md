## 🛠 Development Setup

### 개발 환경

- macOS 및 Xcode
- iOS 26.0 이상 iPhone — 현재 앱 타깃 설정 기준
- ESP32 — 기기 연결 및 감정 전달 기능 확인 시 필요
- Gemini API 키 — AI 감정 판단 기능 사용 시 필요

### 프로젝트 실행

현재 앱은 세로 농장 홈과 가로 부착 모드를 제공합니다.

- 세로 홈에서 기존 3D 양파카와 밭·건초 보관함·포만감을 확인합니다.
- 발화와 홈의 쓰다듬기로 교감을 쌓아 파종·수확·건조·보관·먹이기를 진행합니다.
- 휴대폰을 가로로 돌리면 기존 눈 화면이 나타나고, 세로로 돌리면 농장으로 돌아옵니다.
- ESP32 연결 관리는 홈의 설정 → 하드웨어 연결에서 엽니다.
- 부착 모드에서는 손을 따라 시선을 움직이고, 손동작·음성에 따라 감정과 울음소리로 반응합니다.
- ESP32가 연결되어 있으면 표시 중인 감정을 전송합니다. 눈 화면은 연결 전에도 확인할 수 있습니다.
- 생활 상태는 SwiftData로 저장·복원합니다. 성장·건조·배고픔은 앱을 다시 열면 경과 시간에 따라 반영됩니다.
- 풀은 심은 뒤 6시간 동안 자라고, 수확 후 1시간 말립니다. 건초는 최대 6개까지 쌓으며 완성 후 2시간이 지나면 버려야 합니다. 건초 1개는 포만감을 15% 채웁니다.
- 씨앗 1개당 한 밭씩, 최대 여섯 밭에 심습니다. 남은 씨앗은 보존하며 수확한 밭과 재고가 없는 건초 보관함은 빈 상태로 표시됩니다.
- 양파카는 밭을 돌아다니며 자라는 풀에 물을 주고 주기적으로 목을 늘립니다. 말풍선은 상황에 맞는 이모지만 잠깐 표시합니다.
- 설정에서 수확·배고픔 알림을 선택하고 iPhone 알림 권한을 요청할 수 있습니다.

농장 규칙, 연결 범위와 검증 방법은 [홈 구현 문서](Documentation/HomeImplementation.md)를 참고하세요.

실기기에서는 세로 방향 잠금을 해제한 뒤 양쪽 가로 방향 전환을 확인해 주세요.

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
6. iPhone의 세로 방향 잠금을 해제하고 화면 전환을 확인합니다.
   - **세로:** ESP32 연결 및 연결 상태 확인
   - **가로:** 눈 화면과 상호작용

> 개인 Team 및 Bundle Identifier 변경은 커밋에서 제외합니다. 같은 프로젝트 파일에 공통 설정 변경이 있다면 해당 변경은 포함합니다.

### Gemini 설정

AI 감정 판단 기능을 사용하려면 다음과 같이 설정합니다.

1. `Support/Configuration/GeminiConfig.example.json`을 복사합니다.
2. 복사한 파일을 `OhmSweetOhm/GeminiConfig.local.json`으로 저장합니다.
3. `apiKey`에 본인의 Gemini API 키를 입력합니다.

```json
{
  "apiKey": "PASTE_API_KEY_HERE",
  "model": "gemini-3.5-flash-lite"
}
```

| 설정 | 설명 |
|------|------|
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
├── ContentView.swift          # 화면 방향에 따른 화면 전환
├── Core/
│   ├── Bluetooth/             # ESP32 연결 및 통신 프로토콜
│   ├── DesignSystem/          # 공통 색상
│   ├── Domain/                # 감정 종류 정의
│   ├── Orientation/           # 화면 회전 관리
│   ├── Permissions/           # 권한 관련 UI
│   └── Storage/               # 앱 설정 저장
├── Features/
│   ├── Connection/            # ESP32 연결 화면
│   └── Eyes/
│       ├── Models/            # 감정 판단, 손·음성·움직임 처리
│       ├── Shapes/            # 눈 모양 정의
│       └── Views/             # 눈 화면 및 상호작용 UI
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
| AI | Gemini API, URLSession | 상호작용 맥락에 따른 감정 판단 |
| 하드웨어 | ESP32-S3 | 캐릭터 기기 제어 |
| 펌웨어 | C++, Arduino, PlatformIO | BLE 통신 및 캐릭터 동작 구현 |
