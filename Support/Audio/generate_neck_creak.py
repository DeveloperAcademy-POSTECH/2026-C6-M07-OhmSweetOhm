"""Deterministic, soft two-stroke cartoon creak for the four-second neck stretch."""
import math, random, struct, wave
from pathlib import Path
RATE = 44100
DURATION = 3.6
rng = random.Random(42)
samples = [0.0] * int(RATE * DURATION)
for start, duration, rising in [(0.06, 1.4, True), (2.05, 1.4, False)]:
    phase = 0.0
    for n in range(int(RATE * duration)):
        t = n / RATE
        p = t / duration
        glide = p if rising else 1 - p
        frequency = (620 + 600 * glide) * (1 + .025 * math.sin(2 * math.pi * 18 * t))
        phase += 2 * math.pi * frequency / RATE
        # Gentle stick/slip modulation and weak upper harmonics evoke a small rubber joint.
        slip = .55 + .45 * math.sin(2 * math.pi * (23 + 7 * glide) * t) ** 2
        envelope = math.sin(math.pi * p) ** .7
        envelope *= min(1, t / .04, (duration - t) / .07)
        tone = math.sin(phase) + .23 * math.sin(2 * phase) + .11 * math.sin(3 * phase)
        value = .18 * envelope * slip * (tone + .025 * rng.uniform(-1, 1))
        samples[int(start * RATE) + n] += value
assert max(map(abs, samples)) < .3
output = Path(__file__).resolve().parents[2] / 'OhmSweetOhm/Resources/Audio/YampacaNeckCreak.wav'
with wave.open(str(output), 'wb') as audio:
    audio.setnchannels(1); audio.setsampwidth(2); audio.setframerate(RATE)
    audio.writeframes(struct.pack('<' + 'h' * len(samples), *(int(x * 32767) for x in samples)))
print(f'{output.name}: {DURATION}s, peak={max(map(abs,samples)):.3f}')
