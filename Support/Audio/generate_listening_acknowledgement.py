"""Derive a soft descending acknowledgement from the existing closed-up coo."""
import array
import math
from pathlib import Path
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / 'OhmSweetOhm/Resources/Audio'
SOURCE = AUDIO / 'YampacaVoice_closed-up_1.wav'
OUTPUT = AUDIO / 'YampacaListening_acknowledgement.wav'


def main():
    with wave.open(str(SOURCE), 'rb') as source:
        assert source.getnchannels() == 1 and source.getsampwidth() == 2
        rate = source.getframerate()
        values = array.array('h', source.readframes(source.getnframes()))
    if sys.byteorder != 'little':
        values.byteswap()
    samples = [value / 32768 for value in values]
    # Progressively lower the existing coo, retaining its harmonics and breath.
    start_rate, end_rate = .94, .75
    duration = (len(samples) - 1) / rate / ((start_rate + end_rate) / 2)
    count = int(duration * rate)
    output = [0.0] * int(.02 * rate)
    for index in range(count):
        t = index / rate
        position = rate * (start_rate * t + .5 * (end_rate - start_rate) * t * t / duration)
        left = min(int(position), len(samples) - 2)
        fraction = position - left
        value = samples[left] * (1 - fraction) + samples[left + 1] * fraction
        fade = min(index / (.03 * rate), 1) * min((count - 1 - index) / (.065 * rate), 1)
        output.append(value * fade)
    output += [0.0] * int(.035 * rate)
    rms = math.sqrt(sum(value * value for value in output) / len(output))
    gain = min(.16 / rms, .60 / max(map(abs, output)))
    pcm = array.array('h', (round(value * gain * 32767) for value in output))
    if sys.byteorder != 'little':
        pcm.byteswap()
    with wave.open(str(OUTPUT), 'wb') as destination:
        destination.setparams((1, 2, rate, len(pcm), 'NONE', 'not compressed'))
        destination.writeframes(pcm.tobytes())
    print(f'{OUTPUT.name}: {len(output) / rate:.3f}s, RMS {rms * gain:.3f}')


if __name__ == '__main__':
    main()
