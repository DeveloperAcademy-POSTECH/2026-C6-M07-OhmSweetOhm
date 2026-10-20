# Emotion interpretation checks

Run from the repository root on an Apple Silicon Mac with macOS 26 or later and Xcode:

```sh
swiftc -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionDecisionGate.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionConversation.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionIntelligenceController.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOSpeechUtteranceBuffer.swift \
  Support/Tests/EmotionIntelligenceChecks.swift \
  -o /tmp/oso-emotion-intelligence-checks
/tmp/oso-emotion-intelligence-checks
```

These checks use a scripted model to verify orchestration and also print the local model's availability. They cover short conversation memory, phrase completion, preview reuse, stale-result rejection, cancellation, and fallback. They do not validate model interpretation quality or camera/microphone accuracy.

On an Apple Intelligence-enabled iPhone, rotate the phone to landscape to open the eyes, allow camera/microphone/speech access, and check the debug status. Try praise (happy), a question (questioned), canceled play (disappointed), a greeting with a wave (greeting), an abrupt large open-hand movement (surprised), and a fast fist swing (angry). Neutral input should leave the eyes idle after the current reaction finishes. Repeat with Apple Intelligence disabled to check the existing wave-plus-greeting and fist rules. Confirm rotating back to portrait stops listening and prevents pending AI results from changing the expression.

## Real local-model examples

With Apple Intelligence enabled and its model downloaded, compile the same sources
above with `Support/Tests/EmotionInterpretationExamples.swift` instead of
`Support/Tests/EmotionIntelligenceChecks.swift` (the utterance buffer is optional).
Run the resulting executable to print 24 expected/actual interpretations, including
negation, reassurance, incomplete speech, and corrections to previous turns.
The final count measures this small curated set on the local Mac model; it is not
a measure of iPhone speech recognition accuracy. Failures print the input and status
for diagnosis. Interpretations can vary across model/OS releases.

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
