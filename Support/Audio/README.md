## Listening acknowledgement — 음꾸…

`OhmSweetOhm/Resources/Audio/YampacaListening_acknowledgement.wav` is derived directly from the existing `YampacaVoice_closed-up_1.wav`. A slightly slower, progressively descending resample and soft edge fades retain the existing creature timbre. Duration is about 0.445 seconds, mono 44.1kHz PCM16, RMS 0.16 with peak headroom.

Regenerate only this asset with `python3 Support/Audio/generate_listening_acknowledgement.py`. Preview in **소리 설정 → 음꾸… · 잘 들었어**. Automatic playback requires a confirmed utterance, a pause, and pending emotion judgment. Existing conversation/cooldown guards prevent repeated acknowledgements during a long story; a result that is already ready does not wait for this sound.

This file replaces the previous synthesized listening tone in actual playback. It uses its own gentle source level, calibration v6 and a peak ceiling of 0.8; the large emotion-audio boost is not applied. The previous tone synthesis remains only for existing PCM checks. During playback and a 120ms acoustic tail, microphone delivery is suppressed without cancelling recognition, the transcript, or emotion inference. The separate preview uses the existing pet-playback guard. Emotion sounds, idle calls and firmware packets remain unchanged.

## Idle Korean calls

While the eye screen stays idle for 8 seconds, the app randomly plays one of:

- `OhmSweetOhm/Resources/Audio/YampacaIdle_yangpa.wav` — 양파?
- `OhmSweetOhm/Resources/Audio/YampacaIdle_paka.wav` — 파카?

These use the same rounded, high-register creature coo synthesis as the emotion
sounds, replacing the earlier human Yuna TTS renders. Each has two short notes
with a rising question contour; the labels describe the intended calls, not clear
human Korean pronunciation. Regenerate just these two files with
`python3 Support/Audio/generate_idle_calls.py`.

The files are 44.1 kHz mono 16-bit WAV, about 0.63 and 0.56 seconds long, with
RMS 0.14 and a peak ceiling of 0.65. The iPhone uses `AVAudioPlayer` with volume 1.
The existing emotion audio gain is not applied to these files.

Open **소리 설정 → Idle 음성** to preview either file regardless of the automatic
Idle waiting conditions. Playback errors and the current system volume/output route
are shown there. The Debug eye screen also shows the countdown or why automatic
playback is waiting, such as detected speech, another expression or an open sheet.

The quiet interval starts again after playback finishes. Speech, an emotion
reaction, listening feedback, a wink, an open sheet or backgrounding resets the
timer; missed calls are never queued. Ordinary idle blinking and gaze do not reset it.
Recognition is suspended during playback and for its 200-ms acoustic tail using
the existing pet-vocalizing guard. Neither expression nor BLE output is changed.

# Character vocal direction

These are original **procedural synthetic voice studies**, not sampled Usagi
recordings, a trained/cloned actor voice, or a measured acoustic match. Reference
research used the [official character site](https://www.anime-chiikawa.jp/)
and [this vocal coach discussion](https://kai-you.net/article/96287): short
exclamations, vowel openings, questions expressed by contour, and rolled/trilled
vocal bursts. The original reference audio was not directly auditioned or measured
in this tool session. Pitch values below are our design choices, not measurements
of Usagi. Similarity and perceived naturalness require listening review.

The old implementation repurposed four recordings using pitch/rate changes and
truncated them. The new player uses complete, separate vocal WAVs, with no runtime
time stretching. Old recordings remain in the repository but are no longer used
by `EmotionSoundPlayer`.

| Expression | Acting direction | First-take duration |
| --- | --- | --- |
| Idle emotion cue | Silent on automatic return; separate idle calls are described above | — |
| Greeting | Two tiny rounded rising coos | 0.47 s |
| Happy | Three playful, lightly rising coos | 0.67 s |
| Expectation | Two soft anticipatory coos | 0.50 s |
| Surprised | A small rounded upward squeak | 0.27 s |
| Questioned | A gentle rising hum | 0.36 s |
| Disappointed | A short, soft descending coo | 0.40 s |
| Angry | Two small pouting coos, never a growl | 0.45 s |
| Dizzy | A rounded coo with a slow, shallow wobble | 0.53 s |
| Closed down fast | Short quiet hum | 0.24 s |
| Closed down slow | Soft falling sleepy hum | 0.47 s |
| Closed up | Gentle, satisfied coo | 0.33 s |

The primary direction is **cute, small and gentle**, including negative emotions.
The earlier glottal/formant study was rejected in listening feedback as strange.
It has been replaced with rounded coos dominated by the fundamental and two weak
upper harmonics. There are no glottal buzzes, hard vowel resonances, noisy attacks,
fast amplitude trills, or deep growls. Pitch changes stay in a small high register;
Dizzy uses only 1.4% slow pitch wobble. Attacks take up to 45 ms and releases up
to 105 ms. This is a soft fictional creature sound, not a natural human voice.

Each expression has two deterministic takes with small pitch/duration differences.
They alternate on successful playback. Source PCM assets remain 44.1 kHz, mono,
signed 16-bit, with RMS 0.09 for positive and 0.075 for other expressions and
source peaks below 0.29. At playback, 25-ms edge fades are applied, then all
22 takes are normalized to the same digital RMS target of 0.4 (about -8 dBFS), subject to the peak ceiling.
A single linear gain is limited so the entire buffer stays below peak 0.9;
there is no hard clipping or soft saturation. Per-emotion and
repeat-volume attenuation is superseded by this common reference level.
Normalization changes amplitude, not pitch, duration or acting.

The output now requests an additional +20 dB (10× amplitude) after the 0.4
RMS reference and calibration correction. The same linear peak ceiling still
limits the applied gain: current assets already approach that ceiling, so this
is **not** a claim of 20 dB more digital output or acoustic SPL. Playback status
reports the actual digital increase relative to the previous, unboosted gain at
the same calibration correction. Tests measure this for every take. Reaching a
further 20 dB acoustically requires checking device volume/output and measuring
on the device; changing only this gain cannot achieve it without clipping.
Calibration storage is version 3 so old measurements cannot silently cancel
the new boost or be presented as verified under the changed reference.
The settings view shows the actual route, system volume, post-gain RMS and peak.
Playback repairs an unexpected built-in receiver route to the loudspeaker while
preserving selected external routes, and explicitly sets player/mixer volume to 1.

## 50cm acoustic calibration

The requested target is interpreted as **60–65 dBA at 50cm**, with 62.5 dBA as
the correction midpoint. Because these cues are brief, use **LAFmax** (A-weighted,
Fast maximum during the cue), not an average including pauses. Digital dBFS/RMS
is not acoustic dBA; no SPL value is claimed before physical measurement.
[Apple's outputVolume](https://developer.apple.com/documentation/avfaudio/avaudiosession/outputvolume)
is the user's system volume, not an SPL measurement. A separate calibrated sound
level meter is needed; see [NIOSH measurement guidance](https://www.cdc.gov/niosh/noise/about/app.html).
Do not use the emitting iPhone's own microphone as a 50cm reference.

In the eye screen, open **소리 설정**:

1. Fix the phone's volume, orientation and speaker route in a quiet environment.
2. Place the meter 50cm from the emitting speaker, facing it consistently.
3. Select an emotion and take 1/2; play the complete cue and read LAFmax.
4. Enter the measured dBA. If outside 60–65, the app adds `62.5 - measured` dB
   to that take's correction, bounded to ±24 dB. Replay and remeasure.
5. A measured value in range saves the current correction as verified without
   changing it. Repeat for all 22 takes. Verification is the user's measurement,
   not an automatic acoustic reading.

Calibration is saved per take and matched to system volume and output route.
Changed settings ignore the old correction and require another measurement.
Interrupted or superseded test playback cannot be used to confirm calibration.
The peak ceiling may prevent a requested boost; the UI reports that limitation,
and device volume must be changed and recalibrated. Frequency response, background
noise and speaker processing mean equal RMS alone cannot guarantee equal dBA.
An all-take measurement pass is required to establish the requested range.

The presentation controller's existing sound event fires when the new pose is
published behind closed lids. Neutral is silent. Speech recognition remains
suspended through playback and its 200-ms acoustic tail to avoid reacting to the
pet's own sound. Stop/interruption protection and the completion watchdog remain.
This does not implement simultaneous full-duplex speech listening during a cue.

Regenerate and audition:

```sh
python3 Support/Audio/generate_character_voice.py
```

The full preview is `/tmp/oso-cute-voice-preview.wav`, in table order excluding
Idle, with pauses between emotions. It contains the generator's first-take preview levels, before runtime normalization
and acoustic calibration; use the in-app preview for actual output verification. The second take can be auditioned by triggering the same emotion
again in the app. `/tmp/oso-cute-voice-highlights.wav` provides a shorter
Happy → Angry → Dizzy comparison.

Validate from the repository root:

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/Emotion.swift \
  OhmSweetOhm/AttachedMode/Eyes/Models/Audio/EmotionVoiceCue.swift \
  Support/Tests/EmotionVoiceChecks.swift -o /tmp/oso-emotion-voice-checks
/tmp/oso-emotion-voice-checks
```

Checks cover all 22 unique assets, silence for neutral, format, duration, nonzero
signal, peak headroom, RMS, DC, edge fades and sample continuity. The iOS build
also checks inclusion of the assets and audio player compilation. These checks
cannot establish acting quality or similarity. Audition on an iPhone speaker,
check every expression and rapid interruption, repeat Happy via “궁디팡팡”, shake
for Dizzy, and confirm the speaker never triggers speech reactions itself.


## Farm action audio

The detached farm reuses `YampacaSnackEating.wav` (restored unchanged from
`2e1696c`), `YampacaPettingHappy.wav`, and the existing sleepy
`YampacaVoice_closed-down-slow_1.wav`. The attached eye voice player is unchanged.
`python3 Support/Audio/generate_neck_creak.py` recreates the sole new effect,
`YampacaNeckCreak.wav`: a gentle 3.6-second two-stroke creak aligned with neck
extension and return. It uses deterministic synthesis, soft edges, and a peak
below 0.3, with no external sound samples. Action changes, inactivity and audio
interruptions stop the farm player; repeated view frames do not restart it.
