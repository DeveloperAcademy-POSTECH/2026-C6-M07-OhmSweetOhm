#!/usr/bin/env python3
"""Fail on firmware source-list drift; never silently omit new production code."""
import argparse
import json
from pathlib import Path
import re
import sys
HERE = Path(__file__).resolve().parents[1]
def check(firmware):
    expected = json.loads((HERE / "config/sources.json").read_text())
    problems = []
    for component, sources in expected.items():
        folder = firmware / "main" if component == "main" else firmware / "components" / component
        declared = re.findall(r'"([^"\n]+\.cpp)"', (folder / "CMakeLists.txt").read_text())
        cpp = folder.glob("*.cpp") if component == "main" else (folder / "src").rglob("*.cpp")
        on_disk = {str(p.relative_to(folder)) for p in cpp}
        if set(declared) != set(sources):
            problems.append(f"{component}: added={sorted(set(declared)-set(sources))} removed={sorted(set(sources)-set(declared))}")
        if on_disk != set(declared):
            problems.append(f"{component}: undeclared/missing cpp {sorted(on_disk ^ set(declared))}")
    if problems:
        print("SOURCE_DRIFT\n" + "\n".join(problems), file=sys.stderr)
        return 1
    print("Source manifest matches all production SRCS; excluded: Tb6612Driver, BLE/NFC real transports")
    return 0
if __name__ == "__main__":
    p = argparse.ArgumentParser();p.add_argument("--firmware", type=Path, default=HERE.parents[1] / "IntegratedFirmware")
    sys.exit(check(p.parse_args().firmware))
