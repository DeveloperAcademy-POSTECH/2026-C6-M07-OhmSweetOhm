"""Check real GIF/still silhouettes against the shared FE layout (requires Pillow)."""
from pathlib import Path
from PIL import Image
import re

root = Path(__file__).resolve().parents[1]
source = (root / 'YangpacaHome/CharacterAnimationLayout.swift').read_text()
rows = re.findall(r'case "(Behavior\w+)": \(sourceHeight, sourceFoot\) = \((\d+), (\d+)\)', source)
metrics = {name: (float(height), float(foot)) for name, height, foot in rows}
metrics['BehaviorIdle'] = (421, 601)
for name, (height, foot) in sorted(metrics.items()):
    scale = 421 / height
    offset = (600 - foot) * scale
    still = Image.open(root / f'YangpacaHome/BehaviorAnimations/{name}Still.png').convert('RGBA')
    box = still.getchannel('A').point(lambda a: 255 if a > 150 else 0).getbbox()
    assert abs(box[3] - box[1] - height) < 0.1, f'{name}: source metrics are stale'
    assert box[3] == foot, f'{name}: source foot anchor is stale'
    gif = Image.open(root / f'YangpacaHome/BehaviorAnimations/{name}.gif')
    heights = []
    for index in range(gif.n_frames):
        gif.seek(index)
        b = gif.convert('RGBA').getchannel('A').point(lambda a: 255 if a > 150 else 0).getbbox()
        left, right = 320 + (b[0] - 320) * scale, 320 + (b[2] - 320) * scale
        top, bottom = 600 + (b[1] - 600) * scale + offset, 600 + (b[3] - 600) * scale + offset
        assert 0 <= left < right <= 640 and 0 <= top < bottom <= 640, f'{name}/{index}: clipped'
        assert 594 <= bottom <= 606, f'{name}/{index}: foot moves off ground'
        heights.append(bottom - top)
    assert min(heights) >= 421 * .95 and max(heights) <= 421 * 1.05, f'{name}: scale jumps'
    print(f'{name}: neutral=421px, frames={min(heights):.1f}..{max(heights):.1f}px, feet grounded, no clipping')
print('PASS: all 6 GIFs and stills share a uniform neutral height and foot anchor')
