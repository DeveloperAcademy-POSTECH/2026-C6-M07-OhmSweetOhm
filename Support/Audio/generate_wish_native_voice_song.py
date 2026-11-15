#!/usr/bin/env python3
"""An original, repeatable sung melody from the bundled Yangpaca voice only.
Individual native vocal syllables are tuned to notes by compensating their original
pitch contours. No TTS, instruments, oscillator voices or looping vowel grains.
"""
import array
import math
from pathlib import Path
import sys
import wave

ROOT=Path(__file__).resolve().parents[2]
AUDIO=ROOT/'OhmSweetOhm/Resources/Audio'
RATE=44100


def load(name):
    with wave.open(str(AUDIO/(name+'.wav'))) as f:
        assert f.getsampwidth()==2 and f.getframerate()==RATE
        channels=f.getnchannels()
        values=array.array('h',f.readframes(f.getnframes()))
        if sys.byteorder!='little':values.byteswap()
    return [sum(values[i:i+channels])/(channels*32768) for i in range(0,len(values),channels)]


def smooth(x):
    x=max(0.,min(1.,x))
    return x*x*(3-2*x)


def main():
    happy=load('YampacaVoice_happy_1')
    closed=load('YampacaVoice_closed-up_1')
    # These contours correspond to the original bundled voice-generation profiles.
    syllables=[(happy[:round(.16*RATE)],[610,730,690]),
               (happy[round(.23*RATE):round(.42*RATE)],[670,790,710]),
               (closed[:round(.28*RATE)],[560,640,590])]
    output=[0.]*round(9.55*RATE)
    # G4 B4 D5 D5 B4 A4 G4: a clear rise, repetition, then a settled answer.
    melody=[0,4,7,7,4,2,0]
    for repeat in range(2):
        for note,interval in enumerate(melody):
            source,contour=syllables[2 if note==6 else note%2]
            frequency=392.0*2**(interval/12)
            position=0.;rendered=[]
            while position<len(source)-1:
                u=position/max(1,len(source)-1)
                segment=min(1,int(u*2))
                local=smooth(u*2-segment)
                original=contour[segment]+(contour[segment+1]-contour[segment])*local
                # Preserve natural vocal texture; remove the questioning pitch swoops.
                vibrato=1+.003*math.sin(math.tau*4.4*len(rendered)/RATE)
                ratio=frequency*vibrato/original
                k=int(position);fraction=position-k
                value=source[k]*(1-fraction)+source[k+1]*fraction
                rendered.append(math.tanh(value*1.5)/1.5)
                position+=ratio
            start=round((.15+repeat*4.70+note*.60)*RATE)
            for i,value in enumerate(rendered[:len(output)-start]):
                fade=min(1.,i/(.008*RATE),(len(rendered)-1-i)/(.020*RATE))
                output[start+i]+=value*fade
    mean=sum(output)/len(output)
    output=[x-mean for x in output]
    peak=max(abs(x) for x in output)
    rms=math.sqrt(sum(x*x for x in output)/len(output))
    gain=min(.13/max(rms,1e-9),.65/peak)
    pcm=array.array('h',(round(x*gain*32767) for x in output))
    if sys.byteorder!='little':pcm.byteswap()
    with wave.open(str(AUDIO/'YangpacaWishSong.wav'),'wb') as f:
        f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(pcm.tobytes())
    print(f'Native vocal melody: {len(output)/RATE:.2f}s, G4–D5, peak {peak*gain:.3f}, RMS {rms*gain:.3f}')


if __name__=='__main__':main()
