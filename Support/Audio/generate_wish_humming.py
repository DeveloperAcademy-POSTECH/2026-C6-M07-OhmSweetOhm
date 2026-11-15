#!/usr/bin/env python3
"""Dry, breath-led character humming from complete local Korean speech phrases.
Keep natural consonants, vowel movement and intonation; no repeated pitch grains,
backing instruments, source-video samples or human voice cloning.
"""
import array
import math
from pathlib import Path
import random
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]
RATE = 44100


def load(number):
    with wave.open(str(ROOT / f'Support/Audio/Syllables/Phrase{number}.wav')) as wav:
        rate, channels = wav.getframerate(), wav.getnchannels()
        data = array.array('h', wav.readframes(wav.getnframes()))
        if sys.byteorder != 'little': data.byteswap()
    samples = [sum(data[i:i+channels]) / (32768 * channels) for i in range(0,len(data),channels)]
    peak = max(abs(x) for x in samples)
    audible = [i for i,x in enumerate(samples) if abs(x) > peak * .012]
    start = max(0,audible[0]-round(.025*rate))
    end = min(len(samples),audible[-1]+round(.04*rate))
    return samples[start:end], rate


def render(number, pitch, contour, level):
    source, rate = load(number)
    result, position = [], 0.
    phase = number * .83
    while position < len(source)-1:
        u = position / len(source)
        t = len(result)/RATE
        # Preserve the entire evolving speech waveform rather than looping a vowel.
        scoop = contour * math.sin(math.pi*u) - .75*u
        wobble = .10*math.sin(math.tau*4.8*t+phase) + .17*math.sin(math.tau*1.3*t)
        ratio = 2**((pitch+scoop+wobble)/12)
        k = int(position); fraction = position-k
        value = source[k]*(1-fraction)+source[k+1]*fraction
        result.append(value*level)
        position += rate/RATE*ratio
    # Soft edges retain airy consonants and do not turn each syllable into a pluck.
    for i in range(len(result)):
        result[i] *= min(1.,i/(.012*RATE),(len(result)-1-i)/(.028*RATE))
    return result


def main():
    rng=random.Random('yangpaca-breath-led-humming-v1')
    result=[0.]*round(.12*RATE)
    def inhale(duration=.20, strength=.027):
        low=slower=0.
        breath=[]
        for i in range(round(duration*RATE)):
            u=i/(duration*RATE)
            noise=rng.uniform(-1,1)
            low += .22*(noise-low)
            slower += .025*(noise-slower)
            envelope=math.sin(math.pi*u)**1.5
            breath.append((low-slower)*strength*envelope)
        return breath
    # Short excited calls alternate with slower 'hmm' phrases and unmetered breaths.
    phrases=[(1,7.5,2.0,1.0,.27,False),
             (2,6.2,1.1,.90,.48,True),
             (3,8.2,2.8,.98,.24,False),
             (1,7.0,-1.1,.94,.34,True),
             (2,6.0,1.6,.86,.43,True),
             (4,5.8,-1.7,.82,.25,False)]
    for number,pitch,contour,level,pause,breathing in phrases:
        if breathing:
            result += inhale() + [0.]*round(.075*RATE)
        result += render(number,pitch,contour,level)
        result += [0.]*round(pause*RATE)
    mean=sum(result)/len(result)
    # Gentle compression, with no accompaniment or reverb masking the vocal texture.
    result=[math.tanh((x-mean)*1.15) for x in result]
    peak=max(abs(x) for x in result)
    rms=math.sqrt(sum(x*x for x in result)/len(result))
    gain=min(.13/max(rms,1e-9),.68/peak)
    pcm=array.array('h',(round(x*gain*32767) for x in result))
    if sys.byteorder!='little':pcm.byteswap()
    output=ROOT/'OhmSweetOhm/Resources/Audio/YangpacaWishSong.wav'
    with wave.open(str(output),'wb') as wav:
        wav.setnchannels(1);wav.setsampwidth(2);wav.setframerate(RATE)
        wav.writeframes(pcm.tobytes())
    print(f'Breath-led paka humming: {len(result)/RATE:.2f}s, peak {peak*gain:.3f}, RMS {rms*gain:.3f}; no instruments')


if __name__=='__main__':main()
