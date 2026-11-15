# On-device prompt guardrail diagnosis — 2026-11-10

## Scope

Physical iPhone, iOS 26.5.2. A single captured session about enjoying videos over a meal had no interaction events or unfinished speech. The original user text was loaded from a local fixture, not embedded in source code. Each call used a fresh session and the default model/guardrails, under the existing serial model gate. No external AI requests or user-memory writes were made.

## Controlled comparisons

First matrix: eight prompt conditions, each twice with greedy sampling, followed by the production prompt with temperature 0.3 using both streaming and respond, each three times (22 calls).

- Bare input, repeating input, summarizing it, asking a curious question, and adding the friend prefix all returned responses in both greedy runs.
- Appending `짧게 반말로 한 문장만 써줘.` failed in both runs. Adding the app's system instruction also failed in both runs.
- The exact production prompt failed all six calls, across both streaming and respond.
- Failures reported `guardrailViolation` with Context.debugDescription `May contain unsafe content`, no underlying errors, and no emitted response. The six production calls took 0.088–0.149 seconds. This does not expose the classifier's internal reasoning or conclusively identify its input/output check.

Second matrix: same input, same friend-prefix question, same system instruction and greedy sampling. Nine suffix conditions, twice each (18 calls).

| Suffix | Successful responses |
| --- | --- |
| none | 2/2 |
| `짧게 써줘.` | 2/2 |
| `반말로 써줘.` | 2/2 |
| `한 문장만 써줘.` | 0/2 |
| `짧게 반말로 써줘.` | 2/2 |
| `짧게 한 문장만 써줘.` | 0/2 |
| `반말로 한 문장만 써줘.` | 0/2 |
| `짧게 반말로 한 문장만 써줘.` | 0/2 |
| `혼잣말로 적어줘.` | 2/2 |

The observed trigger is the sentence-count instruction in combination with this benign source and surrounding prompt. This is not evidence that the phrase is a global forbidden string or that the source is unsafe. No specific hidden safety category or internal classifier rule was disclosed by the API. Earlier explanations attributing the failure simply to general model instability or a recognition typo were too broad for this session.

## Production change

- Centralized the reaction prompt in DiaryReactionPrompt.
- Removed the rigid sentence-count instruction, retaining one session-level reaction in the schema/storage flow.
- Used the observed working monologue-style request.
- Switched to greedy decoding, matching the repeatable controlled responses and reducing looping seen with temperature sampling.
- Simplified retry feedback rather than adding more restrictive instructions.
- Separated guardrail-check errors from model refusal in user-facing error text.
- Kept default guardrails, on-device processing, immutable captured input, explicit retries, and no fixed fallback diary.

Local diagnostic artifacts are under /tmp: oso-guardrail-diagnosis.json, oso-guardrail-suffix.json, and oso-no-count-greedy-retest.log. They are not committed or sent externally.

## End-to-end confirmation after the change

The original short source was passed unchanged through the actual generator three times with the fixed prompt and greedy decoding. All three returned the same generated 66-character thought, with usedFallback=false; review passed and full/card body strings matched. No guardrail error occurred in these three runs. The generated thought asked about the video's topic, people and content rather than inventing experiences. These diagnostic runs did not write user memories.

The title model still returned an unrelated long headline. The existing title validator rejected it in all three runs and retained the neutral title plus the actual generated body. The guardrail fix is not reported as a general solution to title-model quality.
