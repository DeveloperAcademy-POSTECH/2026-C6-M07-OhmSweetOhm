# 단문 관찰 일지 실기기 진단 — 2026-11-10

실제 연결된 iPhone 17에서 사용자가 발화했다. Mac 텍스트 검사나 시뮬레이터 결과와 구분한다. 실기기 앱의 콘솔, 세션 저장 데이터, 모델 단계 로그를 함께 대조했다. 앱 데이터는 삭제하지 않았다.

## 음성 입력 테스트

각 문장을 한 번 말하고 2초 기다린 뒤 교감을 종료하고 새 구슬을 열었다.

| 입력 | 실기기 인식·저장 결과 | 일지 결과 |
| --- | --- | --- |
| 나 오늘 집에 가서 밥 먹었어 | 문장 자체는 정확했다. 확정 문장 뒤에 마침표 `.`가 새 미완료 발화로 추가됐다. | 제목·일지·카드가 생성·저장됐다. |
| 나 오늘 레이싱 게임에서 꼴찌해서 슬퍼 | 같은 문장을 띄어쓰기만 다르게 두 번 저장했다. 두 이야기 이벤트 모두 `disappointed`였다. | 양파카 말투 단계에서 모델 요청이 거절되어 기본 문구가 저장됐다. |
| 위 게임 문장 — 인식 수정 패치 후 재검사 | `게임에서` → `게임해서`라는 인식기 단어 수정이 두 번째 발화로 저장됐다. 원문 45자, 확정 발화 2개, 이야기 이벤트 2개였다. | 모델은 한국어 사용 가능 상태였으나 말투 단계에서 `unsupportedLanguageOrLocale`로 실패했다. 기존 결과 보존 경로로 기본 문구가 저장됐다. |

### 음성 경로에서 확인한 원인

- `SpeechUtteranceBuffer`는 전달된 전사와 새 전사의 문자열 접두사를 비교한다. 마침표와 띄어쓰기 수정도 미전달 새 발화로 취급했다.
- 마침표만 있는 발화 제거와 공백·구두점만 다른 결과의 중복 제거를 적용했다. 원본 단문 사례를 회귀 검사에 추가해 통과했다.
- **기존 패치에서는 단어 자체의 뒤늦은 수정이 해결되지 않았다.** 0.5초 무발화 기준으로 이미 ID를 바꾼 뒤 수정된 전사가 도착하면 새 발화가 된다.
- 기존 현대 음성 인식은 `KoreanSpeechTranscriber`에서 텍스트만 전달하고 `isFinal`을 버렸다. 상위 컨트롤러의 타이머가 인식기보다 먼저 확정한 것이 원인이었다.
- 따라서 기존 기록의 `hasUnfinishedSpeech=true`만으로 실제 문장 누락을 단정할 수 없다. 이번 식사 테스트는 본문이 모두 있었고 마침표만 미완료였다.

## 같은 아이폰에서 텍스트를 직접 넣은 대조 검사

진단 전용 고정 입력으로 실행했고 실제 구슬 저장소에는 넣지 않았다.

| 방식 | 식사 문장 | 게임 문장 |
| --- | --- | --- |
| 현재 다단계 생성 | 카드 단계의 `decodingFailure` 재현. 이미 생성한 일지는 보존됐다. | API 응답은 성공했지만, 사용자가 말하지 않은 행동과 취향이 추가됐다. |
| 짧은 단일 생성 요청 | 응답은 성공했지만 양파카 1인칭 대신 설명문이 나왔다. | 응답은 성공했지만 ‘꼴찌하면 당근이 없어진다’라는 허구의 게임 규칙을 추가했다. |

**응답 성공, 저장 성공, 올바른 일지 생성은 서로 다르다.** 짧은 요청으로 바꾸기만 해도 품질 문제가 남았다. 현재 모델의 자기 검토가 허구를 통과시키며, 검토 지침 자체가 이야기 내용처럼 섞이는 출력도 확인했다.

## 저장·조회

- 모델이 반환한 결과와 대체 문구는 실제 구슬 데이터에 저장된다.
- 반복해서 구슬을 열 때는 새 생성 호출 없이 저장된 결과를 읽는 것을 실기기 로그에서 확인했다.
- 현재 `success`나 대체 여부 플래그만으로 모든 단계의 품질을 판단하면 안 된다. 생성 단계 오류와 실제 본문을 함께 검사해야 한다.

## 아직 수정이 필요한 부분

1. 인식기 확정/수정을 동일한 발화 ID로 처리하고, 교감 종료 전에 마지막 인식을 마무리한다. 실제 반복 발화와 인식기의 수정은 구분해야 한다.
2. 단문 입력에 맞게 생성 구조와 출력 형식을 줄이고, 사용자 사건·감정과 양파카의 생각을 분리해서 검증한다. 모델의 승인 불리언만 신뢰하지 않는다.
3. 대체 문구로 저장된 결과를 정상 AI 일지와 구분한다. 생성 실패를 저장 성공으로 숨기지 않는다.
4. 위 두 단문을 다시 실기기에서 각각 한 번만 말해 `발화 1개 → 원래 감정 → 사실 추가 없는 양파카 생각 → 동일 구슬 재조회`를 검증한다.

전체 문제가 해결됐다고 판정하지 않았다. 아래 재검증에서 단어 수정 중복은 해결을 확인했으며, AI 품질과 언어 오류는 남아 있다.


## 발화 확정 버그 수정 — 실기기 재검증 완료

- 음성 결과의 시간 범위와 `isFinal`을 함께 누적한다. 앞에서부터 연속으로 확정된 구간만 발화로 확정하고, 단어·띄어쓰기 수정은 같은 미확정 발화에 반영한다.
- 새 인식기의 무발화 타이머는 미리보기만 전달하며 확정 ID를 증가시키지 않는다. 기존 인식기 역시 실제 final 결과를 받기 전에 타이머로 확정하지 않는다.
- 교감 종료 시 눈 화면과 수집 콜백을 유지한 채 오디오 입력을 닫고 인식기 final 결과를 기다린다. 완료 후에 세션을 저장하고 홈으로 돌아간다. 최대 3초(기존 인식기 2초)를 넘기면 기존 미확정 원문을 보존하고 종료한다.
- 회귀 검사: 실제 레이싱 문장의 단어 수정, 확정 후 다음 구간, 순서가 엇갈린 미확정 구간, 구두점 중복, 음성 버퍼 변환 검사 통과.
- AI 말투 생성의 언어 오류·허구 생성 문제는 이 수정과 별개로 남아 있다. 기존 구슬의 저장된 일지는 변경하지 않는다.


### 실제 발화 재검증 결과

수정 앱에서 같은 레이싱 문장을 사용자가 한 번 발화했다. 인식 결과에는 `꼴찌해서`가 `꼴찌에서`로 인식된 오차가 있었지만, 확정 발화 1개·이야기 이벤트 1개·감정 disappointed·미완료 false로 저장됐다. `speech_finalization_finished success=true`가 `attached_session_closed`보다 먼저 기록됐다. 구슬을 두 번 열어도 재생성하지 않았다.

모델 말투 단계의 `unsupportedLanguageOrLocale`는 여전히 재현됐다. 요약이 여러 fact로 나뉜 뒤 같은 기본 반응을 선택하여 일지에 같은 문단이 두 번 들어가는 별도 버그도 확인했다. 기본 반응의 중복 제거와 현재형 슬픔(`슬프다`·`슬퍼`) 처리 검사를 추가했다. 이 추가 수정은 다음 빌드부터 적용되며, 이미 저장된 일지는 수정하지 않는다.

## 세션 전체 반응 하나로 변경 — v4

- 교감 종료 후 마지막 인식을 확정하는 흐름은 유지한다.
- 문장별 facts/reactions 배열을 제거했다. 긴 입력은 앞부분 요약에 다음 구간을 연결하여 최종 요약 하나로 통합한다. 실제 원문은 그대로 보관한다.
- 전체 요약과 실제 상호작용 기록을 함께 읽어 제목 하나와 일지 하나를 생성한다. 개별 상호작용 문단을 완성 일지 앞에 붙이지 않는다.
- 일지는 줄바꿈 없는 한 문단·1~3문장·70자 이내이며 실제 카드의 최대 4줄도 검사한다. 범위를 벗어나면 재작성하며 화면에서 자르지 않는다.
- 최종 diary와 cardDiary는 동일한 문자열로 저장한다. 구슬·홈·상세 조회에서 같은 본문을 읽는다. 기존 저장 일지는 재생성하지 않는다.
- 상세 성격 지침은 `YangpacaDiaryPersona.md`에 보존하고 실행 지침은 같은 성격을 압축해서 사용한다.
- 형식 오류(decodingFailure)는 횟수 제한 안에서 재시도한다. 모델의 거절과 안전 관련 거절은 우회하지 않는다.
- 분량·문단·완결성 회귀 검사와 저장 회귀 검사 통과. 실기기 고정 입력에서도 fallback 포함 생성 결과가 한 문단이며 카드와 본문이 같음을 확인했다. 모델이 직접 쓴 반응의 성공 여부는 별도로 기록한다.

### v4 최종 고정 입력 검사

식사·레이싱 두 이야기를 연결한 입력에서 최종 요약은 하나였고, 최종 결과는 한 문단 41자·card/full 동일이었다. 다만 AI가 직접 작성한 후보는 길이 초과·사실 왜곡·지침 반복을 보여 모두 배제됐고, 실제 최종 결과는 기본 반응이었다. 세션 단위 생성과 분량 제한은 적용됐지만 기기 모델의 생성 품질은 해결됐다고 보지 않는다. 검사는 저장소를 변경하지 않는 고정 문장으로 수행했다.

## 사용자 요청: 70자 초과 일지 허용

70자 제한과 카드 4줄 적합 여부를 생성 결과의 탈락 기준에서 제거했다. 문장 수 역시 기계적인 탈락 기준으로 사용하지 않는다. 전체 세션에 대한 반응 하나를 생성하는 지침과 사실·시점 검토는 유지한다. 긴 본문을 diary/cardDiary에 동일하게 저장하고, 카드에서는 기존 4줄 미리보기, 전체 일지 화면에서는 스크롤로 전체를 읽는다. 기존에 기본 문구로 저장된 일지는 자동 재생성하지 않는다.

## 영상 시청·일 미완료 발화의 실패 원인 대조

사용자가 지정한 세션 `6E1B0E42-CC6B-4F3C-8B89-9CE2357FB822`을 실제 저장 데이터와 감사 로그로 대조했다. 원문 66자·확정 발화 2개·미완료 false로 수집됐고 전체 요약 단계를 통과했다. 2026-11-10 16:13:29 KST에 반응 단계 decodingFailure가 기록됐으며 16:13:32에는 usedFallback=true로 기본 문구가 저장됐다. 과거 기록에는 후보별 탈락 이유가 없으므로 그때의 세 번 시도 각각을 소급 확정하지 않는다.

동일 아이폰에서 동일 원문을 별도 진단 입력으로 재현했다. 반응 writer의 1·2·3번째 요청 모두 decodingFailure로 끝났다. 내용 길이 검사와 의미 검토에 도달하기 전의 구조화 출력 생성 실패다. 이 오류만으로 모델 내부에서 왜 형식을 완성하지 못했는지(토큰 제한 등)를 더 단정할 수는 없다.

인식기의 한 단어 오차만 수정한 대조 입력에서는 1차 제목 27자로 title_length 탈락, 2차 writer decodingFailure, 3차 122자 후보는 길이 제한 없이 승인됐다. 그러나 이 후보가 실행 지침의 레이싱·꼴찌 예시 문장을 원문 사건에 섞었고, reviewer가 factsMatch=true로 잘못 승인했다. 예시 오염과 검토 실패도 직접 확인했다. 한 번의 비교로 인식 오차가 형식 오류의 유일 원인이라고 단정하지 않는다.

또한 구슬 최초 열기(16:13:26)는 결과 저장(16:13:32)보다 6초 빨랐다. 초기 대기 화면과 최종 기본 문구 저장은 서로 다른 상태다. 진단은 기존 구슬 데이터를 변경하지 않았다.

## v5: plain-text generation and explicit failure states

The runtime no longer requests a Generable title/reaction object or boolean review object. All story examples were removed from runtime instructions. Short sessions (up to 700 characters) retain the entire normalized input without a lossy summarization call. Longer sessions fold chunks into one summary. The reaction is generated as plain text, with an exact leading source echo removed when present. Independent checks reject repeated long passages, instruction echoes, summary copies and missing observer thoughts. Review text recognizes both Korean pass forms while rejecting explicit error language; this is not a claim of reliable semantic verification.

The title is requested only after the body is accepted. Title errors preserve the actual generated body. Body failure leaves result nil, retains the captured session and records the failing stage. No fixed fallback prose is saved. The service owns generation, including explicit retries, so a detail sheet cannot race a separate generator. Failed records are not regenerated on every open. An explicit retry can replace an existing diary only after generation succeeds; failed retries preserve the previous saved text.

Checks passed: persisted errors and transcripts, retry error clearing, explicit replacement retaining photos and raw input, immutable automatic callbacks, long reactions, source echo removal, repeated-output rejection, review parsing, FIFO model queue, and signed device build.

Final device comparison: the corrected afternoon input completed the body/review/title path with a generated question asking why the human started so late. The original recognition containing the misheard word failed with guardrailViolation and produced no fallback diary. Other runs produced a question for that same original input, so the recognition typo is not established as the sole cause. Default English and Korean control prompts succeeded. The device model remains inconsistent for this benign task; app flow fixes are not reported as a complete model-quality fix.

Server AI was proposed as an alternative and user preference is pending. No external AI service has been connected and no transcript has been sent to one. Existing saved diaries remain unchanged unless the user explicitly requests regeneration.

## User decision: on-device processing only

The user explicitly chose to keep processing on the phone. No server AI or cloud fallback is introduced. The physical device reports iOS 26.5.2.

Added a local correction-and-retry control to the saved/failed diary detail. User edits are persisted separately as editedStoryText; rawTranscript, captured utterances and interaction events remain unchanged. Generation takes a snapshot of the edited story if present. Editing alone never creates a diary or overwrites an existing body. Only an explicit retry with a successfully generated result can replace a saved diary. This mitigates speech-recognition errors without making the user repeat the recording, but does not claim to resolve the system model's intermittent refusal.
