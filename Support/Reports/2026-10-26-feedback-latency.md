# Feedback latency audit — 2026-10-26 (Asia/Seoul)

## Measurement scope

Current source was built and installed on the user-confirmed physical iPhone 17,
iOS 27.0.1. The user read three prompted examples. An opt-in DEBUG recorder logged
only uptime, stage names and IDs, not audio, words, credentials or response bodies.
Expression time is animation **start**, not display scan-out or animation completion.
The configured 200ms expression transition may follow that time.

The code audit and controlled benchmarks were run without changing reaction
behavior. The only installed source change was opt-in timing instrumentation.
The provisional optimization below ran only in temporary copies on the Mac.

## Physical-device observations

Offsets are relative to the first detected sound onset in the capture.

| Region | Start marker | Expression start | Observed elapsed |
|---|---:|---:|---:|
| First, short feeling phrase | Detected voice onset 0.000s | 1.823s | 1.823s |
| First, short feeling phrase | Last detected voice sample 0.701s | 1.823s | 1.122s after voice end |
| Second recognized region | First transcript callback 4.619s | 8.847s | 4.228s after first transcript |
| Third recognized region | First transcript callback 10.824s | 15.413s | 4.589s after first transcript |

Voice start/end records were missing for the second and third regions even though
transcript updates arrived. Do not label their timings as acoustic speech-to-eye
measurements, and do not infer ASR latency for those regions. This also reveals
that the existing energy detector does not consistently detect this user's speech.
The first region's energy-based endpoints are approximations to acoustic speech
boundaries, not a calibrated microphone recording or word alignment.

First region breakdown after voice end: latest transcript 1.229s (0.528s after
voice end), local evaluation/inference entry 1.508s (another 0.279s), local expression
start 1.823s (another 0.315s, deferred around a blink/nod). Total 1.122s.
The local evaluation entry is inferred from the synchronous inference-start marker
in the same submission path; it was not independently instrumented.

Second region: request #2 ran 6.110→7.296s (1.186s), its response was discarded,
then #3 ran 7.298→8.440s (1.142s); expression started at 8.847s. Waiting for a
replacement added a 1.142s API call; presentation added 0.407s after its response.

Third region: #4 ran 12.163→13.271s (1.108s), discarded; #5 ran
13.274→14.398s (1.124s), discarded; #6 ran 14.400→15.412s (1.012s), shown at
15.413s. The two replacement calls after the first available response took 2.141s.
These are three examples, not a representative population latency percentile.

## Live API measurements on Mac

Same configured model `gemini-3.5-flash-lite`, same current Swift reasoner,
six synthetic Korean prompts, no private user speech. Current listening schema:
1.054–1.211s, mean 1.131s, median 1.126s; all six returned the expected emotion.
Warm connection reuse was observed after the first request. First-byte waits
were approximately 0.992–1.209s; actual first-byte wait includes remote processing
and network travel and is not server compute time alone.

Existing one-field emotion interface: 0.663–1.110s, mean 0.872s. However,
five of six returned idle for these story prompts. This comparison changes both
prompt and schema and cannot isolate schema overhead or justify replacing the
listening interface. Roughly 0.26s mean savings came with unacceptable sample
behavior; preserving story semantics needs a separate prompt/schema redesign.
Mac results are not iPhone cellular/Wi-Fi latency measurements.

## Controlled queue benchmark (not live speech)

Actual controller/presentation source, injected transcript callbacks and deterministic
mock API response delays. Time starts at the first injected transcript, ends at
expression animation start. Six additions were injected 450ms apart.

| Fixed mock API delay | Current continuous input | Experimental continuous input |
|---:|---:|---:|
| 0.8s | 4.366s | 0.963s |
| 1.2s | 5.125s | 1.360s |
| 1.8s | 5.731s | 1.964s |

Experiment: 120ms stable-prefix wait, 50ms candidate polling, and permit a still
anchored same-utterance result while a newer candidate waits; preserve existing
correction invalidation. On single input with 1.2s API delay, 1.515→1.363s,
only a 0.152s improvement. A local phrase moved 0.316→0.163s.

The large saving is response handling, not changing 250ms to 120ms. This mock
uses repeated compatible positive clauses. It does NOT establish correctness
for sarcasm, implicit emotional reversals, negation or unrelated new content.
The experimental response policy must be refined and regression-tested before
shipping; otherwise an older feeling could appear after a newer opposite feeling.

## Reduction priorities and honest targets

1. Replace unconditional response discard when any newer candidate exists with
   a relevance/age policy. The device trace shows 1.14–2.14s of extra replacement
   API time on these samples. A correct rule must still revoke contradictions.
2. Reduce app-only stabilization/polling delay by about 0.15s, subject to ASR
   correction/error checks. It cannot remove 1.1s of API latency.
3. Prioritize expressions over optional nods: the trace shows 0.31–0.41s of
   local presentation wait. Natural eyelid motion must remain visually coherent.
4. Broaden safe fast paths only with negation/subject tests; the present rule
   matches whole short phrases and does not accelerate most normal stories.
5. Fix voice-endpoint telemetry before claiming full speech-to-eye figures for
   all phrases. Rename existing UI timing to transcript→animation start; the
   current `전체` label does not include acoustic-to-ASR time.

A provisional engineering target is about 1.3–1.8s from an eligible meaning-bearing
transcript to a normal AI-driven expression under the measured ~1.1s API behavior,
without a stale queue. Local supported phrases could target ~0.15–0.25s after
transcript stabilization logic receives them, plus ASR latency and any eyelid wait.
Neither range is a verified acoustic end-to-end result or a hard guarantee.

## Evidence files

- `/private/tmp/oso-device-latency-audit.jsonl` (device timestamp events)
- `/private/tmp/oso-latency-live-results.jsonl` (live current-schema API samples)
- `/private/tmp/oso-latency-compact-results.jsonl` (one-field comparison)
- `/private/tmp/oso-queue-latency-results.jsonl` (current controlled benchmark)
- `/private/tmp/oso-optimized-latency-results.jsonl` (temporary experimental benchmark)

No keys or transcript text were included in this report or captured device log.


## Applied optimization and regression checks

The user subsequently requested implementation. The installed production policy
now uses 120ms stability and 50ms polling. Same-utterance responses with surviving
prefixes remain eligible while newer candidates wait; an explicit text veto blocks
negation, quotation, contrast and recognized conflicting emotion cues. This veto
only blocks a response and never selects a replacement emotion. Different turns,
rewritten anchors and stale decisions retain their cancellation/expiry rules.
It cannot establish all implicit semantic changes, so it is a bounded responsiveness
tradeoff rather than full local language understanding.

Expressions now publish without a fixed wait behind optional nod/blink animation;
existing eyelid motion is not canceled. The timing label explicitly names
transcript→animation-start rather than claiming full acoustic end-to-end latency.

All 13 offline checks passed, including compatible continuous input, conflicting
feeling clauses, negation/corrections, same-turn queue coalescing, expiry and silent
full eye-expression rendering. The signed iPhone build succeeded and was installed.

Production-source controlled benchmark, same injected input and fixed mock API:

| Case | Before | After |
|---|---:|---:|
| Local explicit feeling | 0.316s | 0.153s |
| Single input, API fixed at 1.2s | 1.515s | 1.358s |
| Continuous compatible input, API fixed at 0.8s | 4.366s | 0.978s |
| Continuous compatible input, API fixed at 1.2s | 5.125s | 1.379s |
| Continuous compatible input, API fixed at 1.8s | 5.731s | 1.965s |

These are actual controller execution with mocked network latency on the Mac,
not improved physical speech-to-eye observations. Physical retest is recorded
separately when available.


## First physical retest after response-policy optimization

The user repeated the three examples on the same iPhone. A single run is not
statistically controlled: utterance durations, ASR callback cadence and API load
changed. The first API call took 2.708s, versus 1.637s in the earlier device run.

| Region / endpoint | Original device run | First optimized device run |
|---|---:|---:|
| Short feeling: detected voice end → expression start | 1.123s | 0.570s |
| Short feeling: latest transcript → expression start | 0.595s | 0.158s |
| Long sentence: first transcript → expression start | 4.228s | 4.724s |
| Continuous story: first transcript → expression start | 4.589s | 5.662s |

Do not report the long cases as improved based on the controlled mock benchmark.
They were not improved in this device sample. In the continuous sample, expression
began before later transcript callbacks and final voice-end detection, so the
first-transcript interval includes ongoing speech, not just post-speech delay.

Inspection found a separate setup-clause bottleneck: the stable candidate regex
could select the most recent connector ending (`마쳐서`, `먹어서`) even when an
earlier complete feeling clause existed. Such a request can use network time
before a clearly interpretable feeling is available. Additional production changes
now walk candidates backwards, skip unresolved setup connectors and preserve
explicit feeling predicates even when they end in a connector (e.g. `행복해서`).
New tests cover skipping `오늘 발표를 잘 마쳐서` and selecting the earlier
`정말 좋았어` before `같이 밥을 먹어서`. AI still decides meaning, subject and polarity.
Opt-in capture also records scope/meaning/emotion enum results without source text,
so reasons for a non-expressive reply can be distinguished on the final retest.


## Final device retest after candidate selection fix

The first selected story region (utterance ID 4) produced `story / clear / happy`:
first transcript 9.821s, last transcript 11.998s, detected voice end 11.554s,
request start 12.124s, API response 13.331s, expression start 13.333s.

- First transcript → expression start: **3.512s** (original sample: 4.228s).
- Latest transcript → expression start: **1.335s**.
- Detected voice end → expression start: **1.779s**.
- Inference start → response: **1.207s**.
- Response → expression start: approximately **0.002s**.

Together with the earlier short-phrase result (1.123→0.570s after detected voice
end), this establishes improvement in those individual examples, not a median
or a guaranteed maximum.

The continuous region (utterance ID 5) started requests at 21.715s and 24.772s but
had no response-completion or expression event in the retrieved capture. A second
copy later had the same 60 events. Do not claim a successful continuous-story
physical improvement. Existing capture did not distinguish canceled requests,
API failure and lifecycle shutdown. Additional opt-in trace-end/failure metadata
has been added to source and built successfully; it records only internal error
labels/IDs, not words or audio. The currently installed reaction logic includes
the candidate-selection fix; the later extra failure-trace build has not yet
been installed or physically retested.

A separate synthetic long-prompt live API check compared 256/384/512 output-token
limits twice each. All six returned STOP and valid JSON, using 61–75 output tokens.
Durations were 1.11–1.49s except one 4.65s call. No output truncation was observed;
there is no evidence here that raising or lowering the token cap fixes the missing
continuous response. Keep the existing cap rather than guessing at that cause.

Twelve checks passed in the full parallel run; the existing fixed-320ms nod assertion was scheduling-sensitive under concurrent compilation. It was changed to wait for the nod within its existing 0.8s opportunity window, and the affected check was rerun. Remaining scope
is to identify the missing continuous-response completion on device; the user
was asked for the displayed current AI status to distinguish failure conditions.


The scheduling-robust StoryListeningChecks rerun passed. Together with the twelve
other passing results, all thirteen checks now pass after the affected test rerun;
no product timing was altered to satisfy that assertion. The final signed debug
build (including opt-in failure metadata) also succeeded. The latest installed
phone binary remains the meaning-selection build until another diagnostic install.
