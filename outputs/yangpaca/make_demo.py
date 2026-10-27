import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).parent
SR = 24000
BPM = 112
BEAT = 60 / BPM
# Each phrase spans four bars; one melody note per Korean syllable.
phrases = [
    ([67,69,72, 67,69,74, 76,74,72,69, 67,69,72],
     [1,1,2, 1,1,2, 1,1,1,1, 1,1,2]),
    ([72,72,74,76, 79,76,74, 72,74,76,74, 69,67,69,72],
     [1,1,1,1, 2,1,1, 1,1,1,1, 1,1,1,1]),
    ([67,69,72, 67,69,74, 76,74,72, 74,76,79],
     [1,1,2, 1,1,2, 1,1,2, 1,1,2]),
    ([76,74,72,74, 76,79,76,74,72, 69,72,74,76, 74,72,72],
     [1,1,1,1, 1,1,1,1,1, 1,1,1,1, 1,1,1]),
]
chords = [ [48,52,55], [43,47,50], [45,48,52], [41,45,48],
           [48,52,55], [43,47,50], [41,45,48], [43,47,50],
           [48,52,55], [43,47,50], [45,48,52], [41,45,48],
           [41,45,48], [48,52,55], [43,47,50], [48,52,55] ]
INTRO = 4
TOTAL = INTRO + 64 + 4
audio = [0.0] * int((TOTAL * BEAT + 2) * SR)

def note(midi, start, beats, gain, kind='bell'):
    freq = 440 * 2 ** ((midi - 69) / 12)
    dur = beats * BEAT
    base = int(start * BEAT * SR)
    for i in range(min(int((dur + .18) * SR), len(audio) - base)):
        t = i / SR
        attack = min(1, t / .012)
        release = min(1, max(0, (dur + .18 - t) / .20))
        if kind == 'bell':
            sound = (math.sin(2*math.pi*freq*t) + .22*math.sin(2*math.pi*freq*2*t) + .08*math.sin(2*math.pi*freq*3*t)) * math.exp(-t*2.3)
        else:
            sound = (math.sin(2*math.pi*freq*t) + .16*math.sin(2*math.pi*freq*2*t)) * math.exp(-t*3.7)
        audio[base+i] += gain * attack * release * sound

# Gentle count-in arpeggio.
for b, n in enumerate([60,64,67,72]):
    note(n, b, .8, .15)
for bar, chord in enumerate(chords):
    start = INTRO + bar * 4
    note(chord[0]-12, start, 1.7, .16, 'pluck')
    note(chord[0]-12, start+2, 1.7, .12, 'pluck')
    for j in range(8):
        note(chord[j % 3]+12, start+j*.5, .42, .065, 'pluck')
    # Quiet brushed ticks support the pulse.
    rng = random.Random(bar)
    for beat in [1,3]:
        offset = int((start+beat)*BEAT*SR)
        for i in range(int(.055*SR)):
            audio[offset+i] += rng.uniform(-1,1)*.022*math.exp(-i/(SR*.012))
cursor = INTRO
for pitches, durations in phrases:
    assert sum(durations) == 16
    for pitch, duration in zip(pitches, durations):
        note(pitch, cursor, duration*.90, .25)
        cursor += duration
for n in [48,60,64,67,72]:
    note(n, INTRO+64, 3, .10)
# Short stereo echo gives the demo a soft music-box character.
peak = max(abs(v) for v in audio)
scale = .86/max(peak,1)
with wave.open(str(OUT/'yangpaca-demo.wav'), 'wb') as f:
    f.setnchannels(2)
    f.setsampwidth(2)
    f.setframerate(SR)
    frames = bytearray()
    delay = int(.115*SR)
    for i, value in enumerate(audio):
        echo = audio[i-delay]*.12 if i >= delay else 0
        frames.extend(struct.pack('<hh', int(max(-1,min(1,value*scale))*32767), int(max(-1,min(1,(value*.92+echo)*scale))*32767)))
    f.writeframes(frames)

(OUT/'lyrics.txt').write_text('양파카 — 씨앗이 될 거야\n\nC major · 112 BPM · 4/4\n멜로디·반주 데모 (보컬 없음)\n\n양파카 양파카 오늘은 어디 가\n몽실몽실 구름 타고 너를 만나러 가\n양파카 양파카 내 손을 잡아 봐\n우리 함께 한 이야기가 씨앗이 될 거야\n\n약 2초의 전주 뒤에 첫 줄 시작. 각 줄은 네 마디입니다.\n', encoding='utf-8')
print(OUT/'yangpaca-demo.wav')
