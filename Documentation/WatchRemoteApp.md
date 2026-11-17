# Apple Watch 쇼케이스 리모콘 · #114

워치 앱 자체의 타깃·버튼·전송 UI는 #114에서 관리한다.
‘양파카’ iPhone 앱의 수신과 눈·BLE 연결은 #111에서 관리한다.
현재 통합 버전은 `feat/SCN`이며 설치·실물 검증은 `WatchShowcaseRemote.md`를 참고한다.

별도 저장소나 두 번째 Xcode 프로젝트 대신 기존 프로젝트 안에
`YangpacaRemoteWatch` 타깃과 같은 이름의 실행 스킴을 추가했다.
`YangpacaRemoteWatch/`는 워치 전용 코드이며, 감정·행동 및 명령 타입은
기존 iPhone 타깃과 공유한다.

두 타깃의 `OSO_COMPANION_BUNDLE_IDENTIFIER`를 동일한 개인 iPhone 앱
식별자로 설정하고 같은 개발팀으로 서명한다. 워치 식별자에는
`.watchkitapp` 접미사가 붙는다. 개인 서명 설정 변경은 커밋하지 않는다.

13개 버튼은 기본·인사·기대·기쁨·궁금·놀람·실망·화남·어지러움·손 주기·끄덕임·춤추기·걷기다.
걷기(#117)는 기존 Action 14를 전달하며 눈은 idle로 표시한다.
확인한 펌웨어 `6cad140`은 `walkAction = 14`를 해석해 기존
`WALK_ACTION_STEPS`·`WALK_ACTION_STRIDE_MM` 계획을 실행한다.
앱에서 걸음 수나 서보 동작을 새로 설정하지 않는다.
눈 감기 3종의 독립 버튼은 제외했다. 기존 패킷 인코더를 그대로 사용한다.
춤추기는 Action 13을 전달한다. 2026-11-17 확인한 develop 펌웨어
`d7d87a4`에는 Dance 13과 Walk 14가 모두 지원된다.

즉시 메시지와 응답만 사용하며 오프라인 명령을 저장하거나 자동 재전송하지 않는다.
응답은 iPhone의 요청 수신 여부이며 모터 실행 완료를 보장하지 않는다.
수신기가 없는 iPhone 앱에서는 시연할 수 없다. 현재 SCN의 ‘양파카’ 타깃에는 #111의 수신기가 포함돼 있다.

`Support/Tests/ShowcaseCommandChecks.swift`는 실제 BLE 인코더로 13개 패킷,
기존 번호, 직렬화와 중복·만료·미지원 요청 거절을 검사한다.
