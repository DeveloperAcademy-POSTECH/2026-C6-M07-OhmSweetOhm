"""Render the rocking gait (BAM + IMU filter) to an mp4 with front/side views.
Usage: python render.py <stride_mm> <out.mp4> [seconds]  (needs MUJOCO_GL=egl or a GL context)"""
import os, sys as _s
if _s.platform.startswith("linux"): os.environ.setdefault("MUJOCO_GL", "egl")  # macOS uses its default (CGL)
import sys, numpy as np, imageio, mujoco
from PIL import Image, ImageDraw, ImageFont
from rocking_gait import *
stride = float(sys.argv[1]); out = sys.argv[2]; T = float(sys.argv[3]) if len(sys.argv) > 3 else 8.0
s = Sim(GaitParams(**BASE, stride=stride), bam=True, imu_filter=True); W, H = 640, 544
r = mujoco.Renderer(s.m, H, W)
cams = []
for az, el in ((180, -8), (90, -8)):
    c = mujoco.MjvCamera(); c.type = mujoco.mjtCamera.mjCAMERA_FREE; c.azimuth = az; c.elevation = el; c.distance = 0.75
    cams.append(c)
try: font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 20)
except Exception: font = ImageFont.load_default()
frames = []; hist = []
PH = {"SETTLE": "settle", "PUSH": "tilt (push)", "SWING": "swing", "LAND": "land", "DSP": "double support"}
def on_frame(sim, rec):
    if rec is None: return
    com = sim.d.subtree_com[1]
    imgs = []
    for c in cams:
        c.lookat[:] = [com[0], com[1], 0.13]
        r.update_scene(sim.d, camera=c); imgs.append(r.render())
    img = Image.fromarray(np.concatenate(imgs, axis=1)); dr = ImageDraw.Draw(img)
    dr.text((14, 10), "FRONT (roll)", fill="white", font=font); dr.text((W + 14, 10), "SIDE (stride)", fill="white", font=font)
    sw = "R" if rec["stance"] == "L" else "L"
    txt = (f"t {rec['t']:4.2f}s   phase: {PH[rec['phase']]}   stance {rec['stance']} / swing {sw}\n"
           f"body roll {rec['roll']:+5.1f} deg (+ = left down)   foot lift L {max(0,rec['zl']):4.1f} / R {max(0,rec['zr']):4.1f} mm\n"
           f"BAM STS3215 + 40ms + IMU filter   steps {rec['steps']}   stride {stride:.0f} mm   CoM x {rec['x']-x0[0]:+6.0f} mm")
    dr.rectangle((0, H - 92, 2 * W, H), fill=(0, 0, 0))
    dr.multiline_text((14, H - 86), txt, fill="white", font=font, spacing=6)
    # roll strip chart
    hist.append(rec["roll"]); hx = hist[-200:]
    x1, y0c, w, h = 2 * W - 330, 40, 310, 110
    dr.rectangle((x1, y0c, x1 + w, y0c + h), fill=(0, 0, 0))
    dr.line((x1, y0c + h / 2, x1 + w, y0c + h / 2), fill=(90, 90, 90))
    pts = [(x1 + w * i / 199, y0c + h / 2 - v * (h / 2) / 10) for i, v in enumerate(hx)]
    if len(pts) > 1: dr.line(pts, fill=(255, 200, 60), width=2)
    dr.text((x1 + 6, y0c + 4), "roll (+-10 deg, 4 s)", fill="white", font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14) if hasattr(font, "path") else font)
    frames.append(np.asarray(img))
x0 = [s.d.subtree_com[1][0] * 1000]
rec = s.run(T, on_frame=on_frame, fps=50)
imageio.mimwrite(out, frames, fps=50, codec="libx264", quality=8, macro_block_size=8)
print("frames", len(frames), "fell", rec[-1].get("fell", False), "steps", s.gait.steps)
