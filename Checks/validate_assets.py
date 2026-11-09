"""Validate current artwork references without modifying user images."""
from pathlib import Path
import re

app = Path(__file__).resolve().parents[1] / "YangpacaHome"
sources = "\n".join(path.read_text() for path in app.rglob("*.swift"))
assets = {path.stem for path in (app / "Assets.xcassets").glob("*.imageset")}
unused = sorted(name for name in assets if f'"{name}"' not in sources)
assert not unused, f"Unused asset sets: {unused}"
references = set(re.findall(r'(?:Image\(|UIImage\(named: )"([^"\n]+)"', sources))
bundled_pngs = {path.stem for path in (app / "OrbAnimations").glob("*.png")}
missing = references - assets - {"BehaviorIdleStill"} - bundled_pngs
assert not missing, f"Missing artwork: {sorted(missing)}"
for name in ["Idle", "Walk", "Peek", "Murmur", "Stretch", "Neck"]:
    for suffix in [".gif", "Still.png"]:
        path = app / "BehaviorAnimations" / f"Behavior{name}{suffix}"
        assert path.is_file(), f"Missing animation: {path}"
assert (app / "OrbAnimations" / "MainOrbCalm.gif").is_file()
assert "MainOrbCalmStill" in assets
assert (app / "GuideAnimations" / "AttachGuide.gif").is_file()
print(f"PASS: {len(assets)} current asset sets and all animation resources")
