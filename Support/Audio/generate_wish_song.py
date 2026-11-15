#!/usr/bin/env python3
"""Original sung pa/ka character hook with clear consonants and pitched vowels.
Pa.wav and Ka.wav are local Korean system-voice syllables, not character samples.
Only the rendered celebration song is included in the app bundle.
"""
import array
import math
from pathlib import Path
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]
RATE = 44100
BEAT = 60 / 118


def load_syllable(name):
    with wave.open(str(ROOT / 'Support/Audio/Syllables' / (name + '.wav'))) as wav:
        rate = wav.getframerate()
        channels = wav.getnchannels()
        data = array.array('h', wav.readframes(wav.getnframes()))
        if sys.byteorder != 'little':
            data.byteswap()
        samples = [sum(data[i:i + channels]) / (channels * 32768) for i in range(0, len(data), channels)]
    peak = max(abs(x) for x in samples)
    start = next(i for i, value in enumerate(samples) if abs(value) > peak * .015)
    end = len(samples) - next(i for i, value in enumerate(reversed(samples)) if abs(value) > peak * .015)
    samples = [x / peak for x in samples[max(0, start - int(.006 * rate)):end]]
    reduced = samples[::3]
    small_rate = rate / 3
    half = int(.022 * small_rate)
    candidates = []
    for center in range(half, len(reduced) - half, max(1, int(.008 * small_rate))):
        block = reduced[center - half:center + half]
        energy = sum(x*x for x in block) / len(block)
        best = (0., 1)
        for lag in range(int(small_rate / 400), int(small_rate / 130)):
            a, b = block[lag:], block[:-lag]
            denominator = math.sqrt(sum(x*x for x in a) * sum(x*x for x in b)) + 1e-9
            correlation = sum(x*y for x, y in zip(a, b)) / denominator
            if correlation > best[0]:
                best = correlation, lag
        candidates.append((center * 3, best[1] * 3, best[0], energy))
    donor = max(candidates, key=lambda x: x[2] * math.sqrt(x[3]))
    center, period, _, _ = donor
    voiced = next((x[0] for x in candidates if x[2] > .65 and x[3] > donor[3] * .12), center)
    onset = max(int(.025 * rate), min(int(.11 * rate), voiced - int(.012 * rate)))
    print(name, 'donor pitch', round(rate / period), 'Hz, consonant', round(onset / rate, 3), 's')
    return samples, rate, center, period, onset


def interpolate(values, position):
    index = int(position)
    if index < 0 or index + 1 >= len(values):
        return 0.
    fraction = position - index
    return values[index] * (1 - fraction) + values[index + 1] * fraction


def main():
    syllables = {key: load_syllable(key) for key in ('Pa', 'Ka')}
    duration = 16 * BEAT + .65
    output = [0.] * round(duration * RATE)

    def sing(beat, length, semitone, syllable, gain=1.):
        source, source_rate, center, period, consonant = syllables[syllable]
        count = round(length * BEAT * RATE)
        signal = [0.] * count
        onset_duration = consonant / source_rate / 1.32
        onset_count = min(count, round(onset_duration * RATE))
        # Preserve pa/ka articulation before the sung vowel enters.
        for i in range(onset_count):
            signal[i] = interpolate(source, i / RATE * source_rate * 1.32) * .75
        # Pitch-synchronous grains retain vowel formants while notes sustain.
        formant_shift = 1.65
        grain_half = period / source_rate * RATE / formant_shift
        pulse = max(0., onset_count - .007 * RATE)
        weights = [0.] * count
        vowel = [0.] * count
        while pulse < count + grain_half:
            progress = pulse / max(1, count)
            frequency = 587.33 * 2 ** (semitone / 12)
            frequency *= 1 + .012 * math.sin(math.tau * 5 * pulse / RATE)
            frequency *= 1 - .025 * min(1, progress * 8)
            left = max(0, int(pulse - grain_half))
            right = min(count, int(pulse + grain_half) + 1)
            for i in range(left, right):
                relative = (i - pulse) / grain_half
                window = .5 + .5 * math.cos(math.pi * relative)
                position = center + (i - pulse) / RATE * source_rate * formant_shift
                vowel[i] += interpolate(source, position) * window
                weights[i] += window
            pulse += RATE / frequency
        for i in range(count):
            t = i / RATE
            blend = max(0., min(1., (i - onset_count + .008 * RATE) / (.025 * RATE)))
            value = vowel[i] / max(1., weights[i])
            signal[i] = signal[i] * (1 - blend) + value * blend
            envelope = min(1., t / .005, max(0., (count / RATE - t) / .045))
            signal[i] *= envelope * .52 * gain
        offset = round((.12 + beat * BEAT) * RATE)
        for i, value in enumerate(signal[:len(output) - offset]):
            output[offset + i] += value

    # Four melodic bars: pa-ka pairs, sustained replies and a held final ka.
    notes = [
        (0,.46,0,'Pa'),(.5,.46,0,'Ka'),(1,.46,4,'Pa'),(1.5,.46,7,'Ka'),(2,.88,9,'Pa'),(3,.88,7,'Ka'),
        (4,.46,4,'Pa'),(4.5,.46,4,'Ka'),(5,.46,2,'Pa'),(5.5,.46,0,'Ka'),(6,.88,2,'Pa'),(7,.88,0,'Ka'),
        (8,.46,0,'Pa'),(8.5,.46,4,'Ka'),(9,.46,7,'Pa'),(9.5,.46,9,'Ka'),(10,.88,7,'Pa'),(11,.88,4,'Ka'),
        (12,.46,2,'Pa'),(12.5,.46,4,'Ka'),(13,.88,7,'Pa'),(14,1.75,0,'Ka'),
    ]
    for args in notes:
        sing(*args)
    # Light plucked notes replace the rap percussion.
    for beat in range(0,16,2):
        frequency = 293.66 * 2 ** ([0,4,7,4][(beat // 2) % 4] / 12)
        offset = round((.12 + beat * BEAT) * RATE)
        for i in range(round(.30 * RATE)):
            t = i / RATE
            value = .023 * (math.sin(math.tau * frequency * t) + .18 * math.sin(math.tau * frequency * 2 * t))
            output[offset + i] += value * math.exp(-t / .075) * min(1., t / .003)
    mean = sum(output) / len(output)
    output = [math.tanh((value - mean) * 1.1) for value in output]
    peak = max(abs(x) for x in output)
    rms = math.sqrt(sum(x*x for x in output) / len(output))
    gain = min(.16 / max(rms,1e-9), .72 / peak)
    pcm = array.array('h', (round(value * gain * 32767) for value in output))
    if sys.byteorder != 'little':
        pcm.byteswap()
    path = ROOT / 'OhmSweetOhm/Resources/Audio/YangpacaWishSong.wav'
    with wave.open(str(path), 'wb') as wav:
        wav.setnchannels(1); wav.setsampwidth(2); wav.setframerate(RATE)
        wav.writeframes(pcm.tobytes())
    print(f'Paka-paka song: {duration:.2f}s, peak {peak * gain:.3f}, RMS {rms * gain:.3f}')


if __name__ == '__main__':
    main()
