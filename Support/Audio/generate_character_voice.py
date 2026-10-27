#!/usr/bin/env python3
"""Soft original creature coos: rounded harmonics, tiny breaths, gentle contours.
No sampled voice, vocal cloning, throat growls, fast trills or runtime synthesis.
"""
import array
import math
from pathlib import Path
import random
import sys
import wave

RATE = 44100
ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / 'OhmSweetOhm/Resources/Audio'
# Deliberately fundamental-led: avoid the sharp resonances/buzzy glottal source
# of the previous voice study. Vowels are subtle brightness changes in a coo.
VOWELS = {'u': (.10, .018), 'i': (.19, .038), 'o': (.13, .023), 'm': (.07, .010)}
# start, duration, pitch contour, opening/ending vowel, relative level, wobble Hz.
PROFILES = {
    'greeting': [(0, .18, [570, 700, 650], 'u', 'i', .8, 0),
                 (.25, .17, [630, 730, 650], 'i', 'u', .7, 0)],
    'happy': [(0, .16, [610, 730, 690], 'u', 'i', .75, 0),
              (.23, .19, [670, 790, 710], 'u', 'i', .85, 0),
              (.49, .13, [710, 760, 680], 'i', 'u', .6, 0)],
    'expectation': [(0, .20, [560, 610, 690], 'm', 'u', .7, 0),
                    (.28, .17, [650, 720, 730], 'u', 'i', .75, 0)],
    'surprised': [(0, .22, [610, 790, 700], 'u', 'o', .78, 0)],
    'questioned': [(0, .31, [570, 610, 730], 'm', 'u', .7, 0)],
    'disappointed': [(0, .35, [620, 560, 490], 'u', 'm', .58, 0)],
    'angry': [(0, .15, [620, 650, 580], 'u', 'o', .66, 0),
              (.23, .17, [640, 670, 570], 'o', 'u', .7, 0)],
    'dizzy': [(0, .48, [630, 580, 540], 'u', 'o', .62, 3.2)],
    'closed-down-fast': [(0, .19, [570, 540, 510], 'u', 'm', .48, 0)],
    'closed-down-slow': [(0, .42, [560, 520, 485], 'o', 'm', .42, 0)],
    'closed-up': [(0, .28, [560, 640, 590], 'm', 'u', .54, 0)],
}


def smooth(x):
    x = min(1, max(0, x))
    return x * x * (3 - 2 * x)


def playback_volume(name):
    if name in ('angry', 'surprised'):
        return .56
    if name in ('disappointed', 'closed-down-fast', 'closed-down-slow', 'closed-up'):
        return .48
    return .62


def render(name, variant):
    rng = random.Random('soft-coo-' + name + str(variant))
    time_scale = [1., 1.035][variant - 1]
    pitch_scale = [1., .975][variant - 1]
    notes = PROFILES[name]
    output = [0.] * int((max(n[0] + n[1] for n in notes) * time_scale + .05) * RATE)
    for start, duration, pitches, first, last, gain, wobble in notes:
        duration *= time_scale
        offset = int(start * time_scale * RATE)
        phase = breath = 0.
        micro_phase = rng.random() * math.tau
        for index in range(int(duration * RATE)):
            t = index / RATE
            u = t / duration
            segment = min(1, int(u * 2))
            fraction = smooth(u * 2 - segment)
            f0 = pitches[segment] + (pitches[segment + 1] - pitches[segment]) * fraction
            # A tiny, slow fluctuation; never a growl or machine-gun trill.
            f0 *= pitch_scale * (1 + .0025 * math.sin(math.tau * 4.3 * t + micro_phase))
            if wobble:
                f0 *= 1 + .014 * math.sin(math.tau * wobble * t)
            phase = (phase + f0 / RATE) % 1
            opening = smooth(u)
            second, third = [a + (b - a) * opening for a, b in zip(VOWELS[first], VOWELS[last])]
            angle = math.tau * phase
            voice = math.sin(angle) + second * math.sin(2 * angle) + third * math.sin(3 * angle)
            # Almost inaudible filtered air keeps a warm texture without hiss.
            breath += .035 * (rng.uniform(-1, 1) - breath)
            voice += .018 * breath
            attack = min(.045, duration * .27)
            release = min(.105, duration * .43)
            envelope = smooth(t / attack) * smooth((duration - t) / release)
            envelope *= .92 + .08 * math.sin(math.pi * u)
            output[offset + index] += voice * envelope * gain
    mean = sum(output) / len(output)
    output = [x - mean for x in output]
    rms = math.sqrt(sum(x * x for x in output) / len(output))
    peak = max(abs(x) for x in output)
    # Keep actual emotion dynamics; don't normalize the sleepy coo into a shout.
    target_rms = .09 if name in ('greeting', 'happy', 'expectation') else .075
    scale = min(target_rms / max(rms, .00001), .29 / max(peak, .00001))
    fade = int(.012 * RATE)
    return [x * scale * smooth(i / fade) * smooth((len(output) - 1 - i) / fade)
            for i, x in enumerate(output)]


def write_wav(path, samples):
    pcm = array.array('h', (round(max(-1, min(1, x)) * 32767) for x in samples))
    if sys.byteorder != 'little':
        pcm.byteswap()
    with wave.open(str(path), 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(pcm.tobytes())


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    preview = [0.] * int(.25 * RATE)
    highlights = []
    for name in PROFILES:
        for variant in (1, 2):
            samples = render(name, variant)
            write_wav(OUTPUT / f'YampacaVoice_{name}_{variant}.wav', samples)
            if variant == 1:
                fade = int(.025 * RATE)
                audition = [x * playback_volume(name) * min(1, i / fade, (len(samples) - 1 - i) / fade)
                            for i, x in enumerate(samples)]
                preview += audition + [0.] * int(.45 * RATE)
                if name in ('happy', 'angry', 'dizzy'):
                    highlights += audition + [0.] * int(.5 * RATE)
        print(f'{name}: {len(samples) / RATE:.2f}s, 2 soft takes')
    write_wav(Path('/tmp/oso-cute-voice-preview.wav'), preview)
    write_wav(Path('/tmp/oso-cute-voice-highlights.wav'), highlights)


if __name__ == '__main__':
    main()
