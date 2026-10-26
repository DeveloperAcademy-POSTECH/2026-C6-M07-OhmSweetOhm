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
by `OSOEmotionSoundPlayer`.

| Expression | Acting direction | First-take duration |
| --- | --- | --- |
| Idle | Silent, including automatic return | — |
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
They alternate on successful playback, avoiding identical consecutive sounds.
PCM assets are 44.1 kHz, mono, signed 16-bit. RMS targets are 0.09 for positive
expressions and 0.075 for other expressions; peaks are capped at 0.29 before app
volume. Landscape playback now uses full player/mixer volume (1.0) and lifts
the quiet source PCM by up to 2.5×, limited so the peak stays at or below 0.90.
This replaces the previous 0.48–0.62 playback attenuation. Original recordings,
relative performance dynamics, and edge fades are preserved. The NFC eating
recording uses the same gain/headroom rule. No API or download is needed.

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
Idle, with pauses between emotions. It contains first takes at the app's nominal
playback gain. The second take can be auditioned by triggering the same emotion
again in the app. `/tmp/oso-cute-voice-highlights.wav` provides a shorter
Happy → Angry → Dizzy comparison.

Validate from the repository root:

```sh
swiftc -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0 \
  OhmSweetOhm/Core/Domain/OSOEmotion.swift \
  OhmSweetOhm/Features/Eyes/Models/OSOEmotionVoiceCue.swift \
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
