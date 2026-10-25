# 2026-C6-M07-OhmSweetOhm
<!-- 추후 로고 이미지 추가하기!  -->

## :fireworks: Screenshots

<!-- 추후 스크린샷 추가하기!  -->

## :pushpin: Features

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

개인 Team 및 Bundle Identifier 변경은 `project.pbxproj`에 반영되므로, 커밋할 때 개인 서명 설정 변경은 제외합니다. 파일 전체를 제외하지 말고, 함께 수정한 공통 프로젝트 설정은 포함합니다.

## 🔖 브랜치 전략
```plaintext
타입/#이슈번호/작업내용
작업 내용은 단어가 2개 이상이면 -(dash)로 구분하고 소문자로만 작성합니다.
반드시 이슈 번호를 확인할 것!
```

| 타입 | 설명 |
|------|-------------------------|
| feat | 기능 개발 |
| fix | 버그 수정 |
| refactor | 리팩토링 |
| docs | 문서 변경 |
| chore | 설정, 테스트 등 유지보수 작업 |

## 🌀 커밋 메시지 컨벤션

```plaintext
타입: #이슈번호 간단한 작업 요약
- Description
```
| 타입 | 설명 |
|------|-------------------------|
| feat | 새로운 기능 추가 |
| fix | 버그 수정 |
| refactor | 리팩토링 (기능 변화 없이 코드 개선) |
| style | 코드 포맷팅 (공백, 세미콜론 등 기능 변화 없음) |
| docs | 문서 수정 |
| chore | 빌드/패키지 설정 등 유지보수 작업 |
| test | 테스트 코드 추가 또는 수정 |
| design | 사용자 UI 디자인 변경 |
| rename | 파일명/폴더명 수정 혹은 이동 |
| ci | ci 관련 변경사항 |

## 🏷️ Issue/PR Labels

| 이모지 | 기능 | 설명 |
|--------|------|------|
| 🐞 | Bug | 버그 또는 예상과 다르게 동작하는 문제 |
| 🧹 | Chore | 설정, 파일 정리, 주석 수정 등 기능 변화가 없는 유지보수 작업 |
| 📝 | Docs | 문서 작성 및 수정 |
| 🛠️ | Feature | 새로운 기능, 화면, UI 또는 로직 추가 |
| ♻️ | Refactor | 코드 리팩토링. 구조 개선, 기능 변경은 없음 |
| 🙌 | help wanted | 누군가의 도움이 필요할 때 |

## :people_hugging: Authors

|Chaem|Bino|Kaya|Vince|Neeko|Iri|
| :---: | :---: | :---: | :---: | :---: | :---: |
| <img src="https://avatars.githubusercontent.com/u/120252153?v=4" width="72" alt="chami3i" /> | <img src="https://avatars.githubusercontent.com/u/275245199?v=4" width="72" alt="hobbypedia" /> | <img src="https://avatars.githubusercontent.com/u/265631557?v=4" width="72" alt="huuzlvrin" /> | <img src="https://avatars.githubusercontent.com/u/170944500?v=4" width="72" alt="jaebin401" /> | <img src="https://avatars.githubusercontent.com/u/222495225?v=4" width="72" alt="Parkjeong-eun" /> | <img src="https://avatars.githubusercontent.com/u/212675316?v=4" width="72" alt="unsistty" /> |
| [chami3i](https://github.com/chami3i) | [hobbypedia](https://github.com/hobbypedia) | [huuzlvrin](https://github.com/huuzlvrin) | [jaebin401](https://github.com/jaebin401) | [Parkjeong-eun](https://github.com/Parkjeong-eun) | [unsistty](https://github.com/unsistty) |
| 홍채민 | 김의빈 | 서혜린 | 안재빈 | 박정은 | 이승아 |
