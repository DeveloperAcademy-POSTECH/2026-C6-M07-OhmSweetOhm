#!/usr/bin/env python3
"""기존 양파카 울음 합성기로 두 음절 Idle 소리를 만든다.

사람의 한국어 TTS 대신 둥근 울음 음색과 끝이 올라가는 억양을 사용한다.
양파/파카는 소리 구분용 이름이며 정확한 한국어 발음은 아니다.
이 스크립트는 Idle WAV 두 개만 갱신한다.
"""
import math

import generate_character_voice as voice


CALLS = {
    # 첫 음은 살짝 웅얼거리고 두 번째 음을 올려서 되묻는 느낌을 준다.
    'yangpa': [(0, .24, [570, 650, 610], 'm', 'o', .72, 0),
               (.30, .28, [630, 690, 760], 'o', 'i', .82, 0)],
    # 짧은 첫 음과 더 높은 둘째 음으로 다른 두 음절 울음을 만든다.
    'paka': [(0, .17, [630, 710, 650], 'o', 'u', .76, 0),
             (.24, .27, [680, 730, 790], 'u', 'i', .80, 0)],
}


def main():
    for name, notes in CALLS.items():
        profile = 'idle-' + name
        voice.PROFILES[profile] = notes
        samples = voice.render(profile, 1)

        # Idle은 AVAudioPlayer로 직접 재생하므로 파일 자체 음량을 맞춘다.
        # 선형 배율만 사용해서 기존 울음의 음색과 강약은 유지한다.
        rms = math.sqrt(sum(x * x for x in samples) / len(samples))
        peak = max(abs(x) for x in samples)
        gain = min(.14 / rms, .65 / peak)
        samples = [x * gain for x in samples]

        path = voice.OUTPUT / f'YampacaIdle_{name}.wav'
        voice.write_wav(path, samples)
        print(f'{path.name}: {len(samples) / voice.RATE:.2f}s, '
              f'RMS {rms * gain:.3f}, peak {peak * gain:.3f}')


if __name__ == '__main__':
    main()
