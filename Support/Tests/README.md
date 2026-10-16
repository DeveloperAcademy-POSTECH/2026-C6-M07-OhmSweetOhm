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
