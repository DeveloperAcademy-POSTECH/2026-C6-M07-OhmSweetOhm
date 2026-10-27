# Emotion interpretation checks

## Everyday story listening

The production coordinator requests structured decisions at stable meaning points
during speech and at completed phrases: `scope` (story/petInteraction/uncertain), `intent`
(listen/celebrate/concern/surprise/defer), `intensity`, `confidence`, `petEmotion`,
`meaning` (clear/unfinished/uncertain), a verbatim `evidence` quote (at most 120
characters), and a bounded factual session summary. It uses the existing Gemini configuration,
serial worker, 0.6-second listening throttle (1.5 seconds for legacy emotion requests), eight-second deadline and cancellation gate;
it does not issue a second empathy request alongside emotion inference. Output
is bounded to 256 tokens; `summary` is constrained to an empty string so each
expression does not wait for a generated recap. Finalized recent turns retain context. The legacy emotion-only interface remains covered for
isolated existing checks. No live Gemini request was made for this implementation.

Speech drives expressions independently of camera gestures. Finalized direct
speech can select a full emotion; everyday stories use the existing full happy/angry/surprised/questioned/disappointed/expectation
eye configurations, silently during speech.
Wave and abrupt open-hand movement do not select expressions. A confirmed forceful
fist swing/thrust is the sole hand-only exception and immediately requests Angry.
Hand tracking still supplies gaze positions. Camera resets do not revoke speech
interpretation. New voice activity and
ordinary added words preserve a compatible weak expression and in-flight story
judgment. Rewriting the anchored prefix, explicit correction/contrast markers,
a new stable clause/situation, deadline expiry, explicit reactions and session
changes invalidate outdated judgments. Tail revisions outside the anchor do not.
Incomplete meaning, ungrounded evidence and low-confidence decisions retain neutral
listening; a narrow local rule recognizes only whole explicit feeling phrases such as
“정말 행복해” and “나 지금 너무 화나”. Questions, negations, quotations and
third-person phrases do not match. It never classifies a full story by keywords.
After 250 ms of stable text, the existing full eye pose can appear before the
network reply. AI still verifies context; matching confirmation does not replay
the local cue, while a different valid decision can replace it. Explicit corrections
revoke the provisional reaction. Timings label this path “로컬”.

The input also includes `latestSegment`, the newly added words since the previous
judgment in the same utterance. Full `utterance` remains available for grounding,
negation and references. The prompt prioritizes the newest meaningful clause and
explicit positive feelings (joy, enjoyment, relief and anticipation), rather than
replaying an earlier negative event. Short predicate-complete phrases such as
“기뻐”, “너무 좋았어”, and “정말 행복했어” are eligible for AI interpretation;
local extraction does not assign their emotional meaning.

A changed story emotion can replace a prior reaction immediately, including
angry → disappointed when both use the concern intent. The three-second interval
applies only to repeated identical emotions. `petEmotion` selects the visible story
emotion; `intent` remains internal interpretation metadata. Anger at mistreatment
is empathetic indignation about the event, not anger at the user. Earlier idle-only
story decisions retain intent-based fallbacks for compatibility.
AI diagnostics show presentation/deferral status; the transcript sheet shows the
latest segment separately from the recognized source. The transcript and diagnostics
also show request IDs and local durations from the recognized text snapshot to
inference start, response receipt and expression animation start. These are not
microphone-to-photon measurements and include network/throttle time in inference.
Timing metadata is excluded from model JSON. These are in-memory views.

The local meaning tracker timestamps an unchanged character prefix (120-ms initial
stability setting), excludes unfinished words and extracts candidate clause endings.
A 50-ms loop checks for new candidates, not for periodic expressions. It does not
wait for the entire transcript to stop changing. Predicate endings are opportunity
cues only; the model must separately judge semantic completeness and quote relevant
recognized words. An unchanged prefix can still be incorrectly recognized.

One in-flight inference finishes without cancellation from ordinary added words.
Only the latest stable clause waits behind it; intermediate queued clauses are
replaced. A grounded same-utterance response can be displayed while a compatible
newer candidate waits. Prefix rewrites, a different utterance, corrections, quoted
changes, negation and recognized conflicting feeling cues veto an older result.
The veto never assigns a new emotion; the model interprets the latest candidate.
Explicit corrections still cancel obsolete work immediately. This conservative
text heuristic is not a complete detector of implicit semantic reversals. The minimum listening interval is 0.6 seconds.
A story result older than three seconds is not expressed, even if it returns
inside the eight-second transport/decision budget.
The local presentation deadline also applies after waiting for a nod/blink.

Local nods use stable transcript boundaries and brief speech pauses. Elapsed
speaking time alone no longer triggers a nod. Opportunities expire within 0.8 seconds;
there is no repeating idle/waiting nod timer. Successful nods are at least three
seconds apart and move the entire eye stage down six points and back over 440 ms.
A current grounded expression publishes immediately without an artificial 650-ms
wait behind a nod/blink. The already-running blink or nod finishes independently;
no closing eyelid is abruptly reset. Animation-start telemetry does not establish
the moment photons visibly show the new eyes behind an existing blink.


Listening begins with the existing 160-ms attention transition and persists
through short pauses (1.6-second release) and pending inference. Story expressions leave `displayedEmotion`/sound events/physical commands
unchanged. Story expression weight reaches 1 so the rendered eyes match the existing emotion
poses (including hearts and angry lids). They hold for 1.2 seconds during speech; during a pause they hold for 1–1.6 seconds. They return to listening.
Ordinary speech resumption preserves the response; a meaning correction cancels it. Reduce Motion disables positional nods and autonomous
gaze while retaining static attention and expression changes.

Story memory stays in RAM for the current screen session: up to eight finalized
turns (800 characters each), a summary of at most 480 characters and a ten-minute
inactivity limit. Same-turn revisions replace the old turn; explicit corrections
clear the older summary before inference. Only a current, sufficiently confident
AI answer grounded in a finalized phrase can update it. Provisional interpretations
do not replace the session summary until the exact phrase is finalized. A matching
final confirmation commits the cached recap without a duplicate model call. The latest text and corrections take precedence in the
prompt. Stop/portrait/session restart clears it. The summary is AI-generated;
these bounds and tests do not establish its factual or emotional accuracy.

Run all offline listening and existing interaction regressions:

```sh
python3 Support/Tests/run_listening_checks.py
```

The runner includes the domain/scheduler sources needed by the standalone
Swift commands below. `StreamingListeningChecks` covers continuous transcript
extensions without silence, prefix stability, evidence/meaning checks, in-speech
weak expressions, compatible resumption, correction, direct-interaction deferral
and stale-response/deferred-cue rejection. `StoryListeningChecks` covers opportunities/cooldowns,
partial and uncertain deferral, corrected memory beyond 30 seconds, stale-result
rejection, silent rendering, interruption and separation from direct interactions.
`GeminiEmotionChecks` uses URLProtocol stubs for both schemas and rejects invalid
intents, out-of-range confidence, overlong summaries and emotion-only story output.
Mocks test routing and lifecycle, not live interpretation quality.

Design references: [Bavelas et al., listener responses and gaze](https://onlinelibrary.wiley.com/doi/abs/10.1111/j.1460-2466.2002.tb02562.x),
[socio-cultural perception of robot backchannels](https://www.frontiersin.org/journals/robotics-and-ai/articles/10.3389/frobt.2023.988042/full),
and [different robot listening behaviors](https://link.springer.com/article/10.1007/s12369-023-01008-x).
The implementation uses transcript/pause proxies; it does not measure speaker gaze
windows or prosody. Timing, expression strength and the 0.7 confidence threshold
are initial product tuning values, not validated universal research thresholds.

Device comparison checklist — not yet verified on iPhone:

- [ ] Tell a 15–30-second story; check sustained attention and sparse, well-timed nods.
- [ ] Pause after "오늘 발표했는데…"; there should be no premature emotional expression.
- [ ] Continue with "중간에 말을 까먹었어", "너무 창피했어", then "친구들이 잘했다고 해줘서 괜찮아졌어".
- [ ] Correct yourself mid-story; old concern/celebration must not appear afterward.
- [ ] Continue the same story during empathy/inference; the compatible weak response should survive. Then negate or correct its basis; it should disappear.
- [ ] Speak continuously without an 800-ms pause; a stable meaningful prefix should still be eligible for weak empathy.
- [ ] Delay an AI result beyond three seconds; no outdated expression should appear.
- [ ] Disable networking: local attention/nods should continue with no invented empathy.
- [ ] Confirm story eye cues produce no voice/motor events, and direct hand/speech interactions still work.
- [ ] Compare before/after listening impression, willingness to continue and reaction burden; record participant feedback rather than treating timing values as validated.

## Living interactions

Idle eyes now make a small glance after 4–8 seconds of quiet, with a short hold
and a smooth return. A stationary hand may prompt a brief glance after 9–14
seconds. Fresh hand motion wins over that glance. Listening, pending decisions,
semantic reactions and Reduce Motion suppress autonomous gaze. The display loop
also runs when camera permission is denied, without enabling hand tracking.

After 45 seconds without engagement, ordinary blinks use slower close/open
motion and longer intervals. Listening uses longer ordinary-blink intervals and
flow-based silent nods (see Everyday story listening above). Pending speech decisions retain attention until
completion/cancellation; a silent waiting cue does not pause speech recognition.
These intervals are product tuning values, not measured biological constants.

Vocalizations are suppressed during detected user speech, for 1.5 seconds after
any successful vocalization, and for eight seconds after the same emotion.
Repeats within 25 seconds use 72% of the normal gain. Successful playback still
alternates the existing two recordings. Visual reactions continue when a sound
is suppressed. The existing playback/tail recognition guard remains half duplex.

The physical emotion command now fires when the closed-eye pose is committed,
rather than when the decision is requested. A canceled unpublished decision
therefore cannot start a motor reaction. Six v1 firmware emotion timelines match
the remaining eye duration, including a final 455-ms neutral return. Actual BLE
arrival, display refresh and servo travel are not measured synchronization.
Ear idle gestures now interpolate instead of jumping, then return to neutral.
Arms make small 3–7-degree shoulder changes along the existing Neutral/Drooped
path, retaining calibration and automatic-motion gates. New emotion commands
interrupt idle movement from its current pose. Firmware must be rebuilt and
flashed to observe the motor changes; no device was flashed by these checks.

Compile the conversational-eye command below with
`OSOEmotionVoiceCue.swift` added and `LivingInteractionChecks.swift` replacing
`ConversationEyeChecks.swift`. Run from the repository root. This checks idle
gaze, input priority, vocal cooldown/intensity, all six eye/firmware timing pairs,
blink profiles, waiting cues and cancellation before physical command dispatch.

Host-only motor checks (no Arduino installation or hardware required):

```sh
clang++ -std=c++17 -ISupport/Tests/Firmware -IFirmware/CharacterMotion/include \
  Support/Tests/Firmware/LivingMotionChecks.cpp \
  Firmware/CharacterMotion/src/CharacterController.cpp \
  Firmware/CharacterMotion/src/ear/EarController.cpp \
  Firmware/CharacterMotion/src/ear/EarCalibration.cpp \
  Firmware/CharacterMotion/src/ear/EarPose.cpp \
  Firmware/CharacterMotion/src/ear/EarMotion.cpp \
  Firmware/CharacterMotion/src/arm/ArmController.cpp \
  Firmware/CharacterMotion/src/arm/ArmCalibration.cpp \
  Firmware/CharacterMotion/src/arm/ArmPose.cpp \
  Firmware/CharacterMotion/src/arm/ArmMotion.cpp \
  Firmware/CharacterMotion/src/core/MotionEasing.cpp \
  -o /tmp/oso-living-firmware-checks
/tmp/oso-living-firmware-checks
```

This compiles the production motion controllers with a minimal host Arduino
surface and captures servo angle commands instead of outputting PWM. It verifies
smooth bounded idle changes, neutral returns, emotion interruption and completion.
It does not validate the ESP32 toolchain, PWM, physical clearance or motor noise.

Device comparison checklist — still requires an iPhone and the updated ESP32:

- [ ] Leave the pet alone for 60 seconds; compare quiet pauses and sleepy blinks.
- [ ] Hold a hand still for 20 seconds, then move/hide/reintroduce it in both landscape orientations.
- [ ] Speak for 15 seconds and resume during an AI wait; confirm silent cues and uninterrupted transcript updates.
- [ ] Repeat an emotion rapidly, after eight seconds, and after 25 seconds; compare silence, softer repeat and normal gain.
- [ ] Compare eye, vocal, ear and arm onset/return for the six supported emotions.
- [ ] Interrupt an idle gesture and an emotion with a new emotion; check smooth takeover and motor clearance.
- [ ] Deny camera permission, enable Reduce Motion, rotate to portrait and background/foreground the app.
- [ ] Compare the previous/current versions for perceived liveliness, responsiveness, repetition and distraction.

## Existing emotion checks

Run from the repository root on an Apple Silicon Mac with macOS 26 or later and Xcode. Scripted checks need neither a key nor network access:

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Core/Domain/OSOListeningReaction.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionDecisionGate.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionConversation.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOGeminiEmotionReasoner.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionIntelligenceController.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOSpeechUtteranceBuffer.swift \
  Support/Tests/EmotionIntelligenceChecks.swift \
  -o /tmp/oso-emotion-intelligence-checks
/tmp/oso-emotion-intelligence-checks
```

These checks use a scripted model to verify orchestration and also print Gemini configuration status. They cover short conversation memory, phrase completion, preview reuse, stale-result rejection, cancellation, and fallback. They do not validate model interpretation quality or camera/microphone accuracy.

After configuring Gemini on an internet-connected iPhone, rotate the phone to landscape to open the eyes, allow camera/microphone/speech access, and check the debug status. Try praise (happy), a question (questioned), canceled play (disappointed), a greeting with a wave (greeting), an abrupt large open-hand movement (surprised), and a fast fist swing (angry). Neutral input should leave the eyes idle after the current reaction finishes. Repeat with the Gemini key removed and then with the phone offline to check the existing wave-plus-greeting and fist rules. Confirm rotating back to portrait stops listening and prevents pending AI results from changing the expression.

## Gemini configuration

1. Copy `Support/Configuration/GeminiConfig.example.json` to
   `OhmSweetOhm/GeminiConfig.local.json` if the local file does not exist.
2. Replace `PASTE_API_KEY_HERE` with your Google AI Studio API key, preserving the quotes.
   The default model is `gemini-3.5-flash-lite`; choose a model with free-tier access
   in your project. The request uses Gemini 3 thinking level `MINIMAL`.
3. Build and run again in Xcode. The synchronized app folder automatically copies
   the JSON resource into the app bundle. On the DEBUG landscape eyes screen,
   configuration success appears as `Gemini · 상황 대기`. Try “너 정말 귀엽다”.

The local file is ignored by Git. This direct-key setup is for development devices:
**the key can be extracted from a built app**. Do not distribute an IPA/TestFlight/
App Store build containing it. A shipped app should call a backend that stores the key.
For command-line checks, `GEMINI_API_KEY` and optional `GEMINI_MODEL` environment
variables take precedence over the bundle resource. No secrets or API response bodies
are logged by the integration.

Gemini receives recognized speech, textual descriptions of hand gestures, the current
pet expression and up to three earlier confirmed turns from the last 30 seconds.
Camera frames and microphone recordings are not sent by this integration. Gemini's
free tier may use submitted content to improve Google's products; review the
[official pricing/data-use information](https://ai.google.dev/gemini-api/docs/pricing).

Requests are serialized and start at least 1.5 seconds apart. This is a local throttle,
not a guarantee of remaining within your project's free quota. HTTP 429 pauses requests
for at least 60 seconds (or longer with a numeric `Retry-After`). There are no automatic
retries. Network, quota, key, invalid response and model errors preserve the existing
rule-based reactions. Responses must arrive within the current 8-second decision
window; stale results never change the expression. Actual latency and free-tier quota
must be checked on the intended device/project.

## Gemini transport checks

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Core/Domain/OSOListeningReaction.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOGeminiEmotionReasoner.swift \
  Support/Tests/GeminiEmotionChecks.swift -o /tmp/oso-gemini-checks
/tmp/oso-gemini-checks
```

Uses a stub URLProtocol, with no live API traffic. Checks all twelve expression mappings,
authentication and request contents, malformed/blocked/truncated output, HTTP/network
errors, missing keys and quota cooldown. Semantic examples below **do** use API quota.

In the eyes screen, open **AI 진단** to see failed requests highlighted with the
HTTP code, Gemini's symbolic status (for example `429 / RESOURCE_EXHAUSTED` or
`503 / UNAVAILABLE`), and a suggested check. **진단 복사** includes these details
and the request time. An empty or malformed error body still shows the HTTP code;
network failures retain their URLSession code. Only a bounded uppercase symbolic
status is extracted from error JSON; error messages, bodies and API keys are not
retained. The transport checks cover 429/503 statuses, missing/malformed error
bodies, and exclusion of free-form error text. These checks make no live API calls.

## Real Gemini API examples

With `GEMINI_API_KEY` set in the terminal environment, use the orchestration
compile command at the top of this document with `Support/Tests/EmotionInterpretationExamples.swift` instead of
`Support/Tests/EmotionIntelligenceChecks.swift` (the utterance buffer is optional).
Run the resulting executable to print 24 expected/actual interpretations, including
negation, reassurance, incomplete speech, and corrections to previous turns.
The final count measures this small curated set using Gemini; it is not
a measure of iPhone speech recognition accuracy. Failures print the input and status
for diagnosis. Interpretations can vary across model releases.

The DEBUG eyes screen shows recognized speech, the latest AI input, and the AI
interpretation/request status separately. Memory lasts only for this screen session:
at most three earlier confirmed turns within 30 seconds are sent with each input.
Speech partials reach local listening/keyword handling after 250 ms of stability.
Production Gemini requests wait for a final result or an 800 ms pause with a
complete phrase. Evolving previews are not sent to the API. The explicit local
keyword “궁디팡팡” can still react early. These are transcription stability
windows, not guarantees of total response latency. Rotating back to portrait clears memory.

## Attached-mode integration checks

Build the app target without signing:

```sh
xcodebuild -project OhmSweetOhm.xcodeproj -scheme OhmSweetOhm \
  -configuration Debug -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

On an iPhone with portrait orientation lock off:

- Launch in portrait: only the ESP32 connection screen should appear.
- Connect to an ESP32 and rotate to either landscape direction: eyes appear
  without opening a menu, and the connection remains active.
- Launch while already in landscape: the eyes appear directly.
- Turn back to portrait: camera, speech, audio and eye animation stop;
  the connection screen returns without disconnecting Bluetooth.
- Reenter landscape and background/foreground the app: hand tracking and
  speech resume. Deny permissions, open Settings, grant access and return
  to verify permission recovery.
- Change emotion and reconnect the ESP32: the current expression is sent
  after the device becomes ready.

Bluetooth hardware, camera tracking and microphone recognition require a real
phone and ESP32; compilation and scripted-model checks do not verify them.

## Gaze and blink coordination checks

```sh
swiftc \
  OhmSweetOhm/Features/Eyes/Models/OSOGazeMotion.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOIdleBlinkScheduler.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOListeningCueScheduler.swift \
  Support/Tests/EyeMotionChecks.swift -o /tmp/oso-eye-motion-checks
/tmp/oso-eye-motion-checks
```

Uses deterministic camera samples and blink decisions, without camera access or
wall-clock sleeps. Checks jitter suppression, slow/fast pursuit without overshoot,
brief detection loss, reacquisition during return, 30/120 Hz rendering, blink
cooldown, optional blinking after fixation, and bounded deferral during movement.

On device, hold a hand still, move it slowly then quickly, briefly hide it, and
bring it back while the eyes return to center. Check both landscape directions.
Ordinary blinks close in 120 ms and reopen in 220 ms, with a 75 ms fully closed hold.
Idle intervals are randomized at 3–5 seconds and share a two-second cooldown. A large gaze acquisition can
occasionally prompt a blink after settling; this shares the ordinary blink
scheduler and never interrupts an emotion transition. Check the same flows with
Reduce Motion enabled and after backgrounding/reopening the eyes screen.

These scripted checks validate timing rules; perceived naturalness and camera
noise still need review on the phone used inside the pet.

## Conversational eyes

The microphone tap now drives a local, energy-based activity detector independently
of Gemini and transcription. Activity sustained for 100 ms starts attention; 450 ms
below the release threshold ends it. The detector uses an adaptive noise floor and
hysteresis, but does not distinguish voices from every environmental sound. Check
quiet speech, background music, fan noise and the actual enclosure on the phone.
The pet's own sound playback retains the existing microphone suspension.

During speech, the eyes ease toward the center over 160 ms, the iris assembly
grows by 1.5%, and the lids gently focus, while retaining the current emotion. This is a forward
attention cue, **not face or speaker-location tracking**. Hand tracking continues
underneath and resumes smoothly after attention releases. A speech onset defers
spontaneous blinking for 600 ms; longer speech still permits natural blinks. A
pause can request one acknowledgement blink, subject to the shared blink cooldown
and semantic-transition priority. A new utterance cancels that pending cue.

Waiting for a speech interpretation retains attention, with a bounded release if
no result arrives. Immediate gesture/manual reactions keep priority for two
seconds. Attention and small acknowledgements do not send BLE emotions or play
sounds. Repeated same-emotion results for distinct utterances can make a small
eyelid/iris pulse (including the existing smiling lids); confirming an already
reacted-to partial does not replay it.

All open expressions now change behind closed eyelids: close, briefly hold,
replace the complete eye pose without interpolation, then reopen. Surprise opens
quickly, disappointment opens slowly, and anger uses a firmer pause. Returning
to Idle also uses a deliberate transition blink; already closed expressions only
reopen. An interrupted closing blink is inherited, including its actual closing
deadline, so the new pose is never published before the eyes are fully shut. The existing 1.5-second API throttle, current 8-second
decision window, emotion codes and firmware commands are unchanged.

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Core/Domain/OSOListeningReaction.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEyeConfiguration.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEyePose.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEyeMotionSpec.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOGazeMotion.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOIdleBlinkScheduler.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOListeningCueScheduler.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionPresentationController.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOVoiceActivityDetector.swift \
  Support/Tests/ConversationEyeChecks.swift -o /tmp/oso-conversation-eye-checks
/tmp/oso-conversation-eye-checks
```

These checks exercise activity hysteresis, speech-aware blink scheduling,
interrupted geometry, listening/gesture priority, actual acknowledgement movement
without sound/commands, and stop cancellation. The intelligence checks above also
verify acknowledgement routing and partial/final deduplication.

On device, compare “너 정말 귀엽다” followed by another compliment, a long sentence
with short pauses, and a correction (“당근 줄게… 아니 안 줄 거야”). Move a hand
while speaking to check attention priority. Interrupt an acknowledgement with new
speech and an emotion transition with another emotion. Background the app or turn
to portrait during each phase; all listening/animation tasks must stop and resume
cleanly. Repeat with Reduce Motion enabled, offline, and with the key removed.
Measure speech-onset-to-first-eye-change separately from utterance-end-to-emotion;
the detector/animation settings are not measured end-to-end latency guarantees.

## Yangpaca personality review

Gemini's system instructions describe Yangpaca as an ISFP character: timid but
curious, stubborn and independent, affectionate but shy, emotionally candid,
and comfortable both alone and with a trusted companion. The original seven
emotions express this personality. The reference expression expansion below adds
five more eye choices to the response enum.

On device, check these additional interactions after configuring the key:

| Input/context | Expected reaction |
| --- | --- |
| 처음 보는 장난감이야 천천히 구경해 봐 | questioned: cautious curiosity |
| 싫어도 무조건 내가 시키는 대로 놀아 | disappointed: reluctant refusal |
| 너 정말 귀엽다 | happy: shy affection still feels positive |
| 당근 먹을래? | happy: favorite treat offered |
| 당근 안 줄 거야 | disappointed: negation takes precedence |
| 혼자 편하게 쉬고 있어 나는 옆에 있을게 | idle: comfortable solitude |
| 계속 쓰다듬어 줄게 → 이제 쓰다듬기는 그만 | disappointed: attention ended |
| 오늘은 같이 못 놀아 → 아니 지금 같이 놀자 | happy: quick recovery from sulking |

This is personality conditioning for emotion selection, not an autonomous
behavior system. It does not add touch/noise/carrot detection, ear/body actions,
physical approach/retreat, timed shyness, or persistent affinity/progression.
Only supplied observations and recent conversational context inform the model.
The local immediate gesture rules and offline fallback retain their existing behavior.
Live interpretation quality needs device review; mocked API tests do not measure it.

## Reference expression expansion

The eye renderer now supports all twelve expressions in the supplied reference:

| Expression | Existing assets / behavior |
| --- | --- |
| idle | Original brown iris, pupil, circle highlight |
| greeting | Heart highlights and lower smiling lid; upper lid stays open |
| expectation | Existing sparkle shape enlarged as the main highlight, lower smiling lid |
| happy | Hearts and a narrower smile using both existing eyelid vectors |
| questioned | Exactly two blinks, then four seconds of centered gaze before exit |
| surprised | Existing surprised pupil configuration |
| disappointed | Existing disappointed eyelid vectors |
| angry | Existing angled lids and iris offsets |
| dizzy | Existing brown iris with the pupil/highlights hidden and a rotating white spiral |
| closed-down-fast | White downward curve; 120 ms closing motion |
| closed-down-slow | Same downward curve; 850 ms closing motion |
| closed-up | White upward curve; 220 ms closing motion |

The spiral and closed curves are resolution-independent SwiftUI paths; no new
raster eye images are required. Reduce Motion stops the spiral's rotation. New
choices are available in the manual control row and Gemini's JSON enum, including
hyphenated names for the three closed expressions. Only explicit relevant input
should select eye closure. Strong device shaking also selects dizziness locally,
using Core Motion as described below.

Firmware v1 is unchanged and still accepts only emotion bytes 0...6. The five new
expressions are app-only: the encoder returns no packet for these choices.
Existing seven emotion packets retain their exact bytes. All non-neutral poses
now have original vocal cues; see the character voice notes below.

Compile the conversational-eye command above with
`Support/Tests/EyeExpressionChecks.swift` instead of `ConversationEyeChecks.swift`,
and add `OhmSweetOhm/Core/Bluetooth/OSOBinaryProtocolV1.swift` to its sources.
This exercises distinct eye configurations, fast/slow closure, interruption,
firmware compatibility and the actual two-blink/four-second timeline. It takes
about eight seconds and uses neither the microphone nor Gemini.

`Support/Tests/RenderEyeExpressions.swift` renders a two-row contact sheet using
the production view on macOS. Compile it with the conversational-eye sources
(excluding the other test main), plus `OSOFigmaLayerBlur.swift`,
`OSOFlattenedIrisRay.swift`, `Shapes/OSOEyeShapes.swift`,
`Shapes/OSOAdditionalEyeShapes.swift`, and `Views/YangpacaEyesView.swift` under
`OhmSweetOhm/Features/Eyes/`. Run without DEBUG preview macros and pass an output
PNG path, or use the default `/tmp/oso-eye-expressions.png`.

On an iPhone, tap every expression, compare the two closing speeds, and move a
hand during the Questioned stare. New speech may interrupt the expression, but a
speech pause alone must not add a third blink. Interrupt a closed or dizzy pose
with another expression, rotate to portrait, background the app, and repeat with
Reduce Motion enabled. These checks still require the intended device.


## Eye visual corrections and blink arbitration

The reference review corrections use a single local eye aperture for the sclera,
iris, highlights and lids. The aperture subtracts the existing eyelid paths,
rounds their junctions with the outer eye, then clips the composite once. This
removes the separately scaled mask edges that could expose a thin white outline.
Blink covers use rectangular clipping over the eye bounds rather than applying
a second antialiased sclera mask. At full closure their black edges overlap
slightly, eliminating the thin bright seam where the upper and lower lids meet.
Hearts now live inside each iris assembly, so they share gaze, perspective and
scale. Heart expressions hide pointed sparkles; Angry also hides all stars.
Upper iris shading uses the same local vertical gradient in both eyes.

The entire eye assembly, including closed curves and blink covers, is centered
using its combined sclera bounds. Actual alignment inside the enclosure still
needs device review. Full-blink closed lines are thicker (5.5% of sclera height);
explicit closed-expression curves use 8%, with rounded caps.

A normal blink now holds its fully closed pose for 75 ms, making the deepest
closure visible across multiple 30 Hz frames. Natural blinks occur at 3–5 second
intervals with a shared minimum spacing of two seconds; gaze-settling blinks are
less frequent. A social blink reserves the eyes through the entire reopening,
even after its target progress has returned to zero. A semantic transition can
take over a closing blink without first reopening it. Eye acknowledgements also
postpone overdue natural blinks. Ordinary emotion reactions do not add random extra blinks between their entry
and neutral-return transitions. Questioned counts its entry blink as the first
of its intentional pair, then holds gaze for four seconds before blinking back
to neutral. This preserves the pair without adding a third blink on entry.

Compile the conversational-eye command with `Support/Tests/EyePolishChecks.swift`
in place of `ConversationEyeChecks.swift` to check sparkle suppression, geometric
centering, visible full closure and the social/natural reopening collision. It
also verifies that Happy has only the two intended transition blinks during a
complete reaction.
The expression timeline tests verify that Questioned still has exactly two blinks
and its four-second hold. Render the contact sheet and inspect gaze at both limits,
97% closure and full closure on the intended device; these checks do not replace
physical display/refresh-rate review.

Compile `Support/Tests/EyeRenderChecks.swift` with the same production sources as
`RenderEyeExpressions.swift` (substitute the test main). It renders actual eye
pixels, checks for stray rims outside a fully closed eye's intended line, and
measures both hearts' movement against the iris gaze offset. No API calls are used.


## Blink-led expression changes

`EyeTransitionChecks.swift` uses the conversational-eye compilation sources with
that test as the main. It observes all eight open-eye expression changes and
asserts that the old pose remains during closing, the new pose is published only
at full closure after the configured hold, and an interrupted decision reuses a
single blink. No open-eye morph is used by the presentation controller.

Close / hold / open timings in seconds:

| Transition | Close | Closed hold | Open |
| --- | --- | --- | --- |
| Greeting, Happy, Expectation | 0.12 | 0.075 | 0.22 |
| Surprised | 0.07 | 0.075 | 0.12 |
| Questioned | 0.10 | 0.075 | 0.24 |
| Disappointed | 0.17 | 0.12 | 0.38 |
| Angry | 0.10 | 0.10 | 0.19 |
| Dizzy | 0.12 | 0.12 | 0.28 |
| Automatic neutral return | 0.12 | 0.075 | 0.26 |

Compile `RenderBlinkTransitions.swift` with the same production sources as
`RenderEyeExpressions.swift` to export a looping GIF preview using these actual
profiles. Its default output is `/tmp/oso-blink-transitions.gif`. It previews the
visual timing; perceived liveliness and display refresh still require iPhone
review. Explicit closed-eye expressions keep their fast/slow closure behavior.


## Strong phone shake → Dizzy

The active landscape eyes screen samples Core Motion device motion at 50 Hz.
[Apple's device-motion API](https://developer.apple.com/documentation/coremotion/cmdevicemotion)
fuses accelerometer and gyroscope measurements and separates gravity from user
acceleration. `OSOPhysicalMotionSample` converts acceleration to m/s² and keeps the
device coordinates (+x right, +y top, +z out of screen). Gravity defines physical
up: projecting acceleration against gravity gives the vertical component; the
remaining magnitude gives horizontal acceleration. Shake detection uses total
magnitude so either landscape orientation and all three device axes work without
screen-coordinate remapping. This is acceleration sensing, not position tracking.

`OSOShakeDetector` requires three separate pulses at or above 1.35 g within
700 ms, with at least 80 ms of consecutive strong-sample time accumulated across
those pulses. A pulse must fall below 0.55 g before counting another; pulse starts
are at least 60 ms apart. A single impact, constant acceleration, low motion,
rotation alone and isolated single-frame spikes do not qualify. Sensor gaps over
120 ms clear a partial candidate; samples delayed over 150 ms are ignored.

A qualifying shake immediately requests Dizzy through the existing blink-swap
transition, without Gemini or an API call. It invalidates older AI decisions and
protects the reaction from AI and camera hand gestures for 4.3 seconds, including
its automatic return blink. Manual expression buttons can still interrupt it.
Retriggering requires both a 4.5-second cooldown and 600 ms of quiet acceleration
(below 0.3 g) / rotation (below 0.8 rad/s); continuous shaking does not restart the
animation. Backgrounding or leaving the eyes screen stops sensor updates and
clears detection state. Devices without device-motion support show a DEBUG
status and keep all other interactions available. No motion recording is stored
or sent to Gemini. Firmware v1 remains unchanged; Dizzy is displayed in the app.

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Core/Domain/OSOListeningReaction.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionDecisionGate.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOShakeDetector.swift \
  Support/Tests/ShakeMotionChecks.swift -o /tmp/oso-shake-checks
/tmp/oso-shake-checks
```

Deterministic checks cover all three axes, gravity-based coordinates, gentle
motion, single impacts, rotation, constant acceleration, cooldown, continuous
shaking, quiet rearm, sensor gaps, spikes, invalid samples and AI priority.
On the intended iPhone, open the eyes screen, gently tilt/rotate it, then shake
it firmly back and forth a few times. Confirm a single blink-led Dizzy reaction,
no hand-triggered Angry/Greeting interruption, and a normal return. Let it settle
before trying again; repeat in both landscape orientations and after a background/
foreground cycle. Repeat offline and with camera/microphone access denied. These
initial thresholds still require real-device sensitivity review; scripted tests
and compilation cannot measure the physical feel.


## “궁디팡팡” voice interaction

The recognized phrase `궁디팡팡` directly selects Happy using a local rule before
Gemini availability/quota checks. Whitespace and punctuation are ignored, so
`궁디 팡팡` and `궁디 팡 팡!` also work, including inside longer sentences. The
speech recognizer includes the phrase in its contextual hints. Recognition still
requires microphone/speech permission; hints do not guarantee transcription.

The existing 250-ms stable transcript preview can trigger this reaction without
waiting for the final transcript or a Gemini response. Preview revisions and the
final result for the same utterance ID are consumed once, preventing repeated
blinks/sounds. A new utterance can trigger it again, and the normal blink-led
Happy animation and automatic neutral return remain in use. Older AI decisions
are invalidated when the local reaction starts. The intelligence checks above
cover matching, spacing, incomplete words, offline operation, duplicate results,
new utterances and lifecycle reset. On an iPhone, say the phrase and confirm one
Happy reaction, then say it again after the reaction finishes.


## Original emotion vocal cues

All eleven non-neutral expressions now have two short original synthetic vocal
cues. Neutral returns are silent. The old recording pitch/rate presets have been
replaced with complete WAV performances, alternating takes, normalized levels
and edge fades. The existing blink-swap timing and self-voice recognition guard
are retained. See [voice direction, reference limitations, generation, preview
order and checks](../Audio/README.md). The `EmotionVoiceChecks.swift` command there
verifies all 22 PCM assets; iPhone listening review is still required for tone,
volume, emotional clarity and microphone recovery.


## On-device AI response diagnostics

In the landscape eyes screen, tap **AI 진단** (available in Debug and Release).
The sheet updates elapsed stage durations every 0.5 seconds while open. Each
request has a monotonic request number, local wall-clock time, input source
(speech preview/final or hand gesture), current stage, event timeline and outcome.
The report shows the actual configured model and retains the latest 12 requests
in memory across screen-session stops. Relaunching the app clears the history.

Stages distinguish serial-worker queueing, the local 1.5-second call throttle,
HTTP transport, waiting for a final speech transcript **after an answer arrived**,
and the minimum expression-change interval. The current 8-second decision window includes queueing and throttle time. The
original 3-second budget was increased after real-device first-byte timeouts;
the 1.5-second throttle is unchanged.
The transport event records HTTP request/response byte counts, status codes and
numeric URL errors, including offline (-1009), connection loss (-1005), timeout
(-1001), and cancellation (-999). A received 429 and its subsequent local quota
cooldown are visible separately. HTTP 400/401/403/404/5xx and JSON interpretation
failures retain their distinct existing status messages.

The old generic deadline status has been split by stage. In particular, a
completed AI answer whose partial transcript never finalizes is now labeled
**발화 확정 대기 만료 · AI 응답은 수신 완료**, not a server-response delay.
New transcript revisions, newer situations, immediate local reactions, tracking
resets and leaving the screen record why the earlier decision was discarded.
Late events cannot overwrite a completed trace. A newer queued request does not
remove the old in-flight request's own cancellation deadline.

HTTP transport time includes network setup, transfer and remote server work.
URLSession's additional measurements now separate DNS, connection establishment,
TLS, upload, upload-end-to-first-response-byte waiting, and body download when
those timestamps are available. Connection time may include TLS; do not add the
two together. First-byte waiting still includes remote processing and network
round-trip time; it does not isolate model inference or prove a Google outage.
Acoustic onset-to-transcription latency is not measured. The queued request's
expiry is observed when the serial worker can inspect it; the live queue duration
continues to show time spent waiting meanwhile. An outcome saying “표정 전환 요청”
marks delivery to the presentation controller, not the end of its animation.

To investigate a real iPhone issue:

1. Build/run the updated app, open the eyes screen and say one complete sentence.
2. When the unexpected delay appears, open **AI 진단** and find the latest request.
3. Check which stage consumed the budget; inspect HTTP/error events and outcome.
4. Tap **진단 복사** to copy the bounded metadata report and paste it into this chat.
5. Repeat while offline to confirm the connection error path, and with speech
   revisions to confirm cancellation differs from a network timeout.

Reports contain no API key, HTTP headers, request/response body text, or recognized
speech. There is no automatic upload, persistent logging, or additional Gemini
request. Existing on-screen transcript UI remains separate. The intelligence and
Gemini stub checks above cover stage timing, actual throttle/HTTP/error events,
queueing, finalization-wait expiry, replacement, lifecycle retention, bounded
history and report privacy without live API calls. Physical network behavior and
sheet/copy interaction still require iPhone verification.


### Network-stage details after a three-second cancellation

The first real-device report showed two immediate request starts, no local queue
or throttle wait, and roughly three seconds spent awaiting completed HTTP data.
That report alone does not establish whether connection setup or remote response
waiting consumed the time. It also does not prove that no response bytes arrived.

The request now passes a per-task `URLSessionTaskDelegate` to `data(for:delegate:)`
and captures the observer for that exact request. The delegate converts Apple's
transaction metrics into scalar spans and flags; it retains no request, URL,
headers, IP addresses, body, credentials or transcript. At most the last four
transactions per request are shown, with protocol, cellular/non-cellular,
connection reuse, proxy flag, HTTP code if available, and redirects.

[Apple's timestamp definitions](https://developer.apple.com/documentation/foundation/urlsessiontasktransactionmetrics)
identify the last observed incomplete stage: DNS, TLS, connection, request upload,
waiting for the first response byte after upload, or downloading the response.
Missing values are explicitly **미측정**, including when a connection is reused;
they are never assumed to be zero. Custom URL protocols and some failed requests
may supply no transaction metrics; the report explicitly says this cannot locate
the failure. An incomplete span is elapsed time at task completion/cancellation,
not a prediction of how much longer the server would need.

Metrics commonly arrive at completion/cancellation. They enrich the original
finished request record without changing its outcome, total or phase times.
The captured callback prevents old metrics being attached to a newer request.
The terminal URL error is also retained after deadline expiry: -999 can simply
be the app's own decision-deadline cancellation, not the root network problem.

After rebuilding, reproduce the delay, open **AI 진단**, wait for its network
measurement lines to appear, and copy the report again. If the report says
“전송 완료 후 첫 응답 대기”, connection/upload completed and the remaining wait
includes server work and the return network path. If DNS/TLS/connection remains
incomplete, investigate the device's network path instead. Missing metrics do
not justify either conclusion. Current eight-second decisions, 1.5-second call spacing, quota behavior and
emotion application remain as documented below; no live API
probe or automatic retry has been added. Synthetic timestamp cases and the HTTP
stub tests exercise stage classification without API quota. URLSession timing
availability itself still needs a new real-device report.


### Eight-second response budget after the first-byte timeout report

The second iPhone report showed a reused h2 connection, completed upload, no first
response byte for at least three seconds, and terminal URL error -1001. This
locates the observed wait after upload; it does not prove a model outage or that
a response would arrive at any specific later time. The additional zero-duration
HTTP 200 transaction is not proof of overall inference completion.

`OSOEmotionTiming` now centralizes an **8-second decision lifetime**, **8-second
URLRequest timeout**, and the unchanged **1.5-second minimum request interval**.
Diagnostic headings and per-request expiry labels use the configured budget.
The application deadline still includes queueing/throttle time, so actual network
time available may be less than eight seconds. Timeouts still fall back; no
retry or parallel request was introduced. Local speech attention, shake/keyword
reactions and blink-led expression changes continue independently of remote
inference. Superseded revisions, speech changes, local-priority reactions and
screen lifecycle changes still invalidate an old answer immediately, even if it
returns inside the longer time window.

Requests now explicitly ignore local cached response data. Metrics display
`resourceFetchType` (network, local cache, unknown, or other), so a cache-related
transaction's HTTP 200 cannot be confused with a completed network inference.
The fetch-type label describes Apple's observation, not an inferred diagnosis of
the earlier transaction whose fetch type was not recorded.

The checks assert eight-second production settings and accept a scripted current
answer at 3.25 seconds, while preserving revision invalidation and deadline expiry.
Short three-second controller/gate test configurations keep cancellation and
speech-confirmation expiry regressions fast; production uses eight seconds.
HTTP stub checks verify the request timeout/cache policy. Rebuild on iPhone and
repeat the same input: inspect the received HTTP code/emotion and transport time,
or the updated eight-second timeout plus detailed first-byte metrics if it still
fails. The code change gives slower responses time to finish, but live Gemini
success has not been established by offline tests.


### Live minimal-request observation (2026-10-22, Asia/Seoul)

A limited diagnostic from the development Mac used the existing local key and
configured `gemini-3.5-flash-lite` model. The key was read from its ignored JSON
file, never printed or included in command arguments. A model metadata GET
returned HTTP 200 in 0.24 seconds with `generateContent` support. One synthetic
short Korean greeting request (848 bytes, 70 prompt tokens, 6 output tokens;
MINIMAL thinking, the existing enum JSON schema) returned HTTP 200 / STOP /
`greeting` after **25.02 seconds**. No real user transcript was sent.

This reproduces long API round-trip latency outside the iPhone with a small
prompt. It supports the eight-second deadline explanation but does not isolate
remote inference from network/server queueing or establish a global incident,
free-tier cause, or typical latency from one sample. The production prompt was
not compared: automatic approval review blocked that further external send, and
the user chose **no additional transmissions**. No further live probes were run.
Production timeouts remain eight seconds; they were not stretched to 25 seconds.
Existing local reactions stay available and server failures remain visible.

Diagnostics now explicitly log when a finalized transcript reuses an in-flight,
queued, or already-returned preview. A trace's original “발화 미리보기” heading
therefore does not mean the utterance never finalized. Terminal -999 descriptions
use the recorded cancellation reason: speech revision versus decision deadline
or other cancellation; -1001 remains a URLSession timeout. Tests cover successful
preview reuse without an extra inference and the distinct cancellation labels.


### Reduce speculative request/cancel churn and request size

Production now defaults `allowsSpeechPreviews` to false. Stable partial text still
updates local listening cues, transcript display and explicit keyword reactions,
but does not send an API request. Final speech is submitted once; duplicate final
callbacks with the same utterance ID and text are ignored both during inference
and after completion. While an unfinished utterance is known, a hand event is
retained as context for the final request instead of indirectly sending the
partial speech. New utterances/speech corrections still invalidate older work.
The 800-ms completed-phrase commit boundary and recognizer final callbacks are
unchanged; no extra artificial delay was added. The pre-existing preview path
remains explicitly opt-in for scripted regression checks, not enabled in the app.

The repeated long-form personality instructions were condensed to 2,184 UTF-8
bytes while retaining the shy/curious/affectionate/stubborn ISFP personality,
negation and target handling, recent context, all twelve choices, key carrot/
coercion examples and the JSON-only result. A basic transport test request is
bounded below 4 KB, versus the roughly 7.8 KB observed in the earlier iPhone logs.
The model, endpoint, MINIMAL thinking, 128-token cap, JSON schema, eight-second
budget and quota policy are unchanged. No silent model substitution or local
semantic fallback was added. Existing explicit local reactions remain local.

The actual defects this fixes are premature canceled requests, duplicate final
submission, partial speech leaking through gesture submission, and redundant
request instructions. This does **not** establish the internal cause of the
observed 25-second round trip or prove its resolution. The user again declined
live comparison requests; this change was verified with mocks and an iOS build,
without more external API traffic. Live model interpretation quality after prompt
compression and real-device response latency remain unverified.

Scripted checks assert zero model calls across changing partials and hand events,
one call on completion, no duplicate final replay, preserved gesture context,
rejection of superseded replies, and immediate local keyword behavior. Legacy
preview-specific checks explicitly opt in and remain covered. Transport checks
validate request size, generation settings, the twelve-choice schema, decoding
and failure handling. On-device diagnostics should now label normal speech
requests “발화 확정”; a continued first-byte timeout is evidence of remaining
remote latency, not evidence this call-coalescing change sped up the server.


### Immediate listening and interruption (2026-10-24)

Acoustic voice activity now invalidates older inference, held results and deferred
emotions before the next transcript arrives. The existing utterance IDs and
revision gate continue to protect transcription corrections. Hand interpretation
cannot submit an old transcript while acoustic speech is active. Listening,
receipt and reaction waiting are separate conversation states, not emotion codes.

The existing attention overlay starts with voice activity. Speech end schedules
a small silent receipt blink; resuming speech cancels queued receipt cues and
small acknowledgements. An expression that has entered its blink but has not yet
published its new pose is canceled, retaining the visible emotion. Existing
immediate gesture protection remains in force. A retained non-neutral expression
still returns to neutral instead of remaining stuck after cancellation. Eye cues
do not invoke the vocalization guard or stop recognition.

AI diagnostics now include a bounded 48-event in-memory interaction timeline:
voice onset/end, final transcript, request acceptance/start, current API result
and the view observing the published expression pose. Request numbers connect
this timeline to transport-stage details. Timestamps use system uptime seconds;
pose observation is not a measurement of physical display refresh or animation
completion. No transcript or credentials are added to the report. The existing
800-ms commit boundary, 250-ms preview, API model and local phrase scope remain
unchanged. No live API probe was used for this change.

The intelligence and conversational-eye checks above cover speech-onset rejection
before transcription, correction without partial API calls, deferred reaction
cancellation, delayed receipt cancellation, unpublished expression cancellation,
visible-pose preservation and silent acknowledgement. On the intended iPhone,
check “오늘 좋았는데… 사실은 힘들었어”, resume speech during API waiting and
receipt blinks, and repeat the same emotion. Confirm recognition text continues
updating during silent eye cues. Physical latency and recognition continuity
still require that device check; these scripted tests cannot measure them.

## Continuous story emotion handoff (2026-10-26)

The production listening path can react to a completed clause while transcription
continues. Short explicit feeling clauses at the end of a longer story now share
the local fast path, including `너무 창피했어` and `지금은 괜찮아졌어` after
`친구들이 잘했다고 해줘서`. Questions, quoted speech, negated feelings and
standalone third-person feelings remain outside that narrow rule. Gemini still
receives the complete candidate for context and checks the reaction; a matching
confirmation does not replay the local expression.

Comma boundaries (including full-width commas without a following space), polite
`요` endings and `좀` are supported, so `너무 창피했어요` and `지금은 좀
괜찮아졌어요` do not need the network for their first reaction. A comma following
a subject alone does not split away that subject; `친구가, 행복해요` stays outside
the fast path. Polite topic particles such as `친구는요` are not predicate boundaries.

When the entry greeting or another direct expression occupies the eyes, the latest
eligible listening reaction waits until the eyes are available. Local decisions
have the same eight-second bounded eligibility window as inference. Raw transcript
updates cancel a queued reaction on corrections, missing evidence, questions,
quotations or a contradictory continuation; neutral decisions, a new direct action
and stop also cancel it. Only the latest queued feeling can appear, without requiring
another transcript or an AI confirmation. `checkNaturalFeelingVariants`,
`checkFeelingDuringGreeting` and `checkPendingPresentation` exercise these paths
with offline inference and the actual presentation controller.

Continuation markers such as `근데` and `지금은` invalidate obsolete inference but
preserve already displayed empathy. A new candidate must extend beyond the newest
marker, so an old stable prefix cannot be submitted again while the continuation
is incomplete. `latestSegment` focuses on the words after that boundary while
`utterance` retains the full story. Explicit corrections and recognition rewrites
still invalidate unsupported visible reactions.

A visible listening expression stays through ongoing speech or pending inference,
bounded by eight seconds from its presentation. Clear neutral decisions and speech
ending allow it to fade; a different emotion replaces it without a neutral gap,
using a 200-ms pose morph (immediate with Reduce Motion). Story responses are no
longer discarded solely for taking three seconds: they must still satisfy the
request deadline, current revision, verbatim evidence and latest-story relevance.
The latest clause waiting behind another inference uses that same bounded window,
so three seconds of queueing cannot silently prevent its submission.

`StreamingListeningChecks` replays the presentation story with continuous voice
activity and production 0.6-second request spacing: concern appears locally,
survives the following setup, and changes to relief before either AI confirmation.
It checks no duplicate old-clause request, no vocal cue, current results after
3.1 seconds, expired-result rejection and correction cancellation.
`StoryListeningChecks` checks the direct concern-to-happy pose interpolation.
These are offline checks; microphone transcription quality, physical animation
and live Gemini timing still need iPhone verification. No live API probe is used.

## Forceful fist reaction sensitivity

Angry's local camera rule now requires a closed fist moving at least 24% of the
image at 1.6 normalized units/second, or a thrust with palm-scale area growth of
at least 2.6x and relative linear growth of 3/second. Both must occur within
80–240 ms with an intermediate frame confirming motion. Thrusts also need a
minimum palm scale and absolute growth, rejecting distant landmark noise.
Ordinary approach, slow movement, one-frame jumps, and gestures interrupted by
tracking loss/open hands do not qualify. The three-second cooldown is unchanged.
Camera measurements approximate a forceful gesture; they cannot confirm contact.

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Features/Eyes/Models/OSOHandTrackingTarget.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOFistGestureRule.swift \
  Support/Tests/FistGestureChecks.swift -o /tmp/oso-fist-checks
/tmp/oso-fist-checks
```

Checks replay 10/15/30 Hz movement, approach, forceful swings/thrusts, single-frame
jumps, distant scale noise, tracking loss, open hands, invalid/stale samples and
cooldown/reset behavior. On iPhone, compare bringing a hand near the camera and
holding it there with a short, forceful fist swing/thrust. Verify in both landscape
orientations and different lighting. Physical sensitivity still needs device review.

## Speech-led expressions and fist-only Angry (production policy)

`OSOGreetingInteractionController` routes speech judgments directly to expression
or acknowledgement callbacks, without requiring a matching gesture. Greeting,
Happy and other direct speech reactions therefore work with no visible hand.
The local Happy keyword also reaches presentation on speech alone. Speech
classification remains independent of hands (`usesHandContext: false`).

Open-hand motion and waves cannot trigger Greeting or Surprised. The production
coordinator no longer runs those gesture classifiers or uses the former
`OSOEmotionAgreementRule`. That rule remains only for isolated legacy checks.
Hand tracking for gaze is unchanged. A confirmed forceful fist swing/thrust can
trigger Angry without speech; ordinary approach, holding a fist and landmark noise
still fail the existing detector. Its three-second cooldown remains, with two
seconds of immediate-reaction protection. A fist reaction cancels older inference
so a late speech result cannot replace it. Device shake, manual expressions and
neutral returns retain their existing behavior.

`InteractionRoutingChecks` compiles the actual production coordinator with a
host-only speech adapter and scripted intelligence. It verifies speech-only Happy
and Greeting, no expressions/inference from open-hand motion, standalone fist
Angry, immediate-reaction protection, and speech surviving camera reset.
`FistGestureChecks` separately covers force thresholds, noise and cooldowns.
Both run with the offline listening test runner above. No microphone, camera,
Bluetooth or live Gemini calls are used by these tests.

On iPhone, verify no expression change from a wave or a fast open-hand movement;
confirm the eyes can still track the hand. Say a greeting/praise without showing a
hand and check the resulting expression. Try a forceful fist with no speech, a
stationary fist, and a gentle approach. Resume speech after the short Angry
protection, and rotate/background/reopen to check lifecycle recovery.


## Emotion console diagnostics

Run the app with the Debug configuration and filter the Xcode console by
`EmotionFlow`, `EmotionPresentation`, or `EyeTimeline`. No environment variable
is needed. `EmotionFlow` uses request numbers and system uptime to connect HTTP
status/bytes, candidate count, prompt block reason, finish reason, JSON decode
field paths, parsed decision values, evidence grounding, revision/deadline checks
and the final applied/held/discarded outcome. Response bodies, speech text, API
keys and headers are not printed.

`EmotionPresentation` reports the received request number (or `local`), display
eligibility, confidence/intensity, queue conditions, expiry and displayed listening
emotion. `EyeTimeline` reports direct expression requests and pose commits.
A listening expression uses `listeningEmotion` and its overlay weight, so its
`표시 중` status is the relevant presentation event. These logs confirm published
state, not physical screen refresh. Logs are compiled out of Release builds.


## Compact emotion API contract (2026-10-26)

The production listening API now returns four fields: `state` (`story`,
`petInteraction`, `unfinished`, `uncertain`), `emotion`, `confidence`, and a short
verbatim `evidence` (at most 24 characters). The adapter constructs the existing
local `OSOListeningDecision`: state supplies scope/meaning, emotion supplies
intent, expressive clear responses use a fixed mild intensity of 0.5, and summary
is empty. Unfinished/uncertain states always become neutral deferred decisions,
even if an expressive emotion is returned. Confidence >= 0.7, exact evidence
matching, speech/revision/deadline checks and presentation gating still apply.
The app no longer asks the model to independently estimate expression intensity.

Instructions are condensed, output is capped at 128 tokens instead of 256,
and network input retains the complete latest utterance/segment, speech-final
flag, current emotion and at most two recent conversation turns. Duplicate story
memory, summaries and hand context are omitted on this speech-only API path.
Longer-term conversation context is consequently no longer available to this
classifier. The legacy emotion-only API is unchanged. The model, MINIMAL
thinking, eight-second timeout/deadline and request spacing are unchanged.

The console reports the compact contract and before/after input byte counts.
`GeminiEmotionChecks` checks the four-field schema and bounded request size,
full latest-utterance preservation, recent context selection, all story/direct
emotion mappings, low-confidence and incomplete/uncertain deferral, invalid
values and the transport errors. Its representative compact listening request
is 2,925 bytes (the exact size depends on the utterance/context).
The offline checks establish encoding/decoding and orchestration behavior;
actual Gemini latency and interpretation quality require a device run.
No live API requests are made by these tests.
