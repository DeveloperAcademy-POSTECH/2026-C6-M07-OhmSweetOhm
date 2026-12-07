#!/usr/bin/env python3
"""Original rhythmic creature-vocal celebration, using the app's existing voice assets.
Tempo and phrasing are original design choices, not measurements or a transcription
of the linked video. No source-video samples, lyrics, or cloned human voice are used.
"""
import array
import math
from pathlib import Path
import random
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / 'OhmSweetOhm/Resources/Audio'
RATE = 44100
BPM = 142
BEAT = 60 / BPM


def load(name):
    with wave.open(str(AUDIO / name), 'rb') as wav:
        assert wav.getsampwidth() == 2 and wav.getframerate() == RATE
        channels = wav.getnchannels()
        data = array.array('h', wav.readframes(wav.getnframes()))
        if sys.byteorder != 'little':
            data.byteswap()
        mono = [sum(data[i:i + channels]) / (channels * 32768) for i in range(0, len(data), channels)]
    peak = max(abs(value) for value in mono)
    # Trim the soft lead-in so short syllables retain a clear rhythmic onset.
    start = next(i for i, value in enumerate(mono) if abs(value) > peak * .12)
    return [value / peak for value in mono[max(0, start - 150):]]


def main():
    voices = [load('YampacaVoice_closed-up_1.wav'),
              load('YampacaVoice_happy_1.wav'),
              load('YampacaVoice_surprised_1.wav')]
    length = .20 + 24 * BEAT + .65
    mix = [0.] * round(length * RATE)
    rng = random.Random('yangpaca-original-wish-rap-v1')

    def add(offset, values):
        start = round(offset * RATE)
        for index, value in enumerate(values[:len(mix) - start]):
            mix[start + index] += value

    def syllable(at, beats, pitch, voice=0, accent=.70, trill=False, final=False):
        source = voices[voice]
        duration = beats * BEAT
        position = 0.
        result = []
        for index in range(round(duration * RATE)):
            t = index / RATE
            u = t / duration
            # Speech-like scoops and falling endings, rather than held scale notes.
            contour = (2.5 * math.exp(-u * 9) - 3.0 * u)
            if final:
                contour += 9 * math.sin(math.pi * u)
            ratio = 2 ** ((pitch + contour) / 12)
            position += ratio
            k = int(position)
            if k + 1 >= len(source):
                result.append(0.)
                continue
            fraction = position - k
            value = source[k] * (1 - fraction) + source[k + 1] * fraction
            envelope = min(1., t / .006, max(0., (duration - t) / .025))
            # A few quick gated syllables give the rolling creature interjections.
            gate = (.45 + .55 * max(0., math.sin(math.tau * 25 * t))) if trill else 1.
            result.append(value * envelope * accent * gate * .36)
        add(.20 + at * BEAT, result)

    # Six original bars: repeated short call, syncopated reply, then a rising payoff.
    patterns = [
        [(0,.28,0),(.5,.25,0),(.75,.25,3),(1,.45,5),(1.75,.22,0),(2,.28,0),(2.5,.25,-2),(2.75,.25,0),(3,.55,3)],
        [(0,.27,0),(.5,.25,0),(.75,.25,3),(1,.45,7),(1.75,.22,3),(2,.25,0),(2.33,.25,0),(2.66,.25,0),(3,.65,-3)],
        [(0,.30,3),(.5,.24,3),(.75,.24,0),(1,.45,-2),(1.5,.26,0),(2,.60,5),(2.75,.25,3),(3,.55,0)],
        [(0,.25,0),(.33,.25,0),(.66,.25,3),(1,.40,7),(1.75,.23,3),(2,.27,0),(2.5,.25,0),(2.75,.25,5),(3,.65,7)],
        [(0,.26,3),(.5,.25,0),(.75,.25,3),(1,.40,5),(1.5,.26,3),(2,.28,0),(2.5,.25,-2),(2.75,.25,0),(3,.55,3)],
        [(0,.25,0),(.33,.25,3),(.66,.25,5),(1,.65,7),(2,.26,3),(2.5,.25,0),(2.75,.25,3),(3,.82,5)],
    ]
    for bar, pattern in enumerate(patterns):
        for i, (beat, duration, pitch) in enumerate(pattern):
            syllable(bar * 4 + beat, duration, pitch,
                     voice=2 if duration > .6 else (1 if i % 3 == 0 else 0),
                     accent=.88 if beat in (0, 2) else .70,
                     trill=duration > .5 and bar in (1, 3), final=bar == 5 and i == len(pattern) - 1)

    # Quiet original percussion supports the flow without obscuring the creature voice.
    for beat in range(24):
        result = []
        phase = 0.
        for index in range(round(.11 * RATE)):
            t = index / RATE
            phase += math.tau * (58 + 85 * math.exp(-t / .012)) / RATE
            result.append(.065 * math.sin(phase) * math.exp(-t / .028) * min(1., t / .002))
        if beat % 2 == 0:
            add(.20 + beat * BEAT, result)
        else:
            pop = [rng.uniform(-1, 1) * .035 * math.exp(-(i / RATE) / .012)
                   for i in range(round(.06 * RATE))]
            add(.20 + beat * BEAT, pop)

    mean = sum(mix) / len(mix)
    mix = [math.tanh((value - mean) * 1.25) for value in mix]
    peak = max(abs(value) for value in mix)
    scale = min(1.25, .72 / peak)
    pcm = array.array('h', (round(max(-1., min(1., value * scale)) * 32767) for value in mix))
    if sys.byteorder != 'little':
        pcm.byteswap()
    output = AUDIO / 'YangpacaWishSong.wav'
    with wave.open(str(output), 'wb') as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        wav.writeframes(pcm.tobytes())
    rms = math.sqrt(sum((value * scale) ** 2 for value in mix) / len(mix))
    print(f'Original wish rap: {length:.2f}s, {BPM} BPM, mono PCM16, peak {peak * scale:.3f}, RMS {rms:.3f}')


if __name__ == '__main__':
    main()
