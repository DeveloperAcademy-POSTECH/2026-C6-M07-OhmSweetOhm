# Emotion interpretation checks

Run from the repository root on an Apple Silicon Mac with macOS 26 or later and Xcode. Scripted checks need neither a key nor network access:

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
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
rule-based reactions. Responses must arrive within the existing 3-second decision
window; stale results never change the expression. Actual latency and free-tier quota
must be checked on the intended device/project.

## Gemini transport checks

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOGeminiEmotionReasoner.swift \
  Support/Tests/GeminiEmotionChecks.swift -o /tmp/oso-gemini-checks
/tmp/oso-gemini-checks
```

Uses a stub URLProtocol, with no live API traffic. Checks all seven emotion mappings,
authentication and request contents, malformed/blocked/truncated output, HTTP/network
errors, missing keys and quota cooldown. Semantic examples below **do** use API quota.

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
Partials are previewed after 250 ms of stability; ambiguous reactions wait for a
final result or an 800 ms pause with a complete phrase. Explicit short greetings,
thanks, and affection may react early. These are transcription stability windows,
not guarantees of total response latency. Rotating back to portrait clears memory.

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
  Support/Tests/EyeMotionChecks.swift -o /tmp/oso-eye-motion-checks
/tmp/oso-eye-motion-checks
```

Uses deterministic camera samples and blink decisions, without camera access or
wall-clock sleeps. Checks jitter suppression, slow/fast pursuit without overshoot,
brief detection loss, reacquisition during return, 30/120 Hz rendering, blink
cooldown, optional blinking after fixation, and bounded deferral during movement.

On device, hold a hand still, move it slowly then quickly, briefly hide it, and
bring it back while the eyes return to center. Check both landscape directions.
Ordinary blinks close in 100 ms and reopen in 200 ms, with a 15 ms closed hold.
Idle intervals remain randomized at 2–4 seconds. A large gaze acquisition can
occasionally prompt a blink after settling; this shares the ordinary blink
scheduler and never interrupts an emotion transition. Check the same flows with
Reduce Motion enabled and after backgrounding/reopening the eyes screen.

These scripted checks validate timing rules; perceived naturalness and camera
noise still need review on the phone used inside the pet.

## Yangpaca personality review

Gemini's system instructions describe Yangpaca as an ISFP character: timid but
curious, stubborn and independent, affectionate but shy, emotionally candid,
and comfortable both alone and with a trusted companion. The existing seven
emotions express this personality; the response schema is unchanged.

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
