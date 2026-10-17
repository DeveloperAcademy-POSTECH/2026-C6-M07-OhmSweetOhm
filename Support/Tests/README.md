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

On an Apple Intelligence-enabled iPhone, open **AI Pet 눈**, allow camera/microphone/speech access, and check the debug status. Try praise (happy), a question (questioned), canceled play (disappointed), a greeting with a wave (greeting), an abrupt large open-hand movement (surprised), and a fast fist swing (angry). Neutral input should leave the eyes idle after the current reaction finishes. Repeat with Apple Intelligence disabled to check the existing wave-plus-greeting and fist rules. Confirm closing the eyes screen stops listening and prevents pending AI results from changing the expression.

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
not guarantees of total response latency. Closing the screen clears memory.

## User-test readiness checks

```sh
swiftc -D DEBUG -parse-as-library \
  OhmSweetOhm/Core/Storage/OSOMaterialInventoryStore.swift \
  OhmSweetOhm/Core/Storage/OSOWalkSessionStore.swift \
  OhmSweetOhm/Core/Storage/OSOTestEventStore.swift \
  OhmSweetOhm/Features/AR/Walk/PetCamWalkViewModel.swift \
  Support/Tests/UserTestReadinessChecks.swift -o /tmp/oso-readiness-checks
/tmp/oso-readiness-checks
```

Uses an isolated defaults suite and a Live Activity stand-in, with the production
walk view model and storage. Checks active-walk restoration, resumed discovery
thresholds, material migration, crash recovery during reward delivery, event
persistence, completion deduplication, and CSV quoting.

On device, verify these before distributing the test build:

- Deny camera/microphone/speech permissions, open Settings from the app, grant
  access and return. Camera and speech controls must recover without reinstalling.
- Start a walk, collect material, lock the screen or terminate the app, then reopen
  AR. Resume or finish the pending walk; materials must be delivered once.
  Recovered time stops at the last checkpoint (background entry or at most 15
  seconds earlier while foregrounded); time spent with the app terminated is
  excluded. Leaving AR preserves the unfinished walk.
- Scan a difficult floor for 20 seconds, retry and return home. After a session
  failure/interruption, use the same recovery actions to place the pet again.
- Finish the AR introduction through snack selection, leave AR and reenter: the
  introduction stays hidden. The AR help book can explicitly replay it.
- Settings > 테스트 기록 > 기록 CSV 내보내기 saves a CSV through the file exporter.
  Logs contain a local installation ID, version/build, UTC timestamp, local day,
  event time zone, event/outcome, optional duration and count. They contain no
  pet names, transcripts, recordings, camera frames or location coordinates.
  No logs are automatically uploaded.

Events: `app_active`/`app_background`, `interaction_call`/`interaction_petting`/
`interaction_feed`, `walk_started`/`walk_resumed`/`walk_interrupted`/`walk_finished`,
`training_opened`/`training_started`/`training_failed`/`training_interrupted`/
`training_completed`, `voice_attempt_failed`, `speech_failed`,
`permission_denied`, `ar_scan_failed`/`ar_scan_retry`/`ar_scan_completed`,
`ar_session_failed`/`ar_session_interrupted`, and AR onboarding completion/replay.
Training opening is separate from a voice-training attempt (first snack drag).
