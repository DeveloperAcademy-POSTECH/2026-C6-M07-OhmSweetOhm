#!/usr/bin/env python3
"""Offline speech routing, resampling and progressive Korean transcript checks."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "OhmSweetOhm/AttachedMode/Eyes/Models/Speech"

for name in ("SpeechAudioInputChecks", "SpeechRecognitionUpgradeChecks"):
    with tempfile.TemporaryDirectory(prefix="oso-speech-") as directory:
        sources = [MODELS / "SpeechAudioInput.swift"]
        if name == "SpeechRecognitionUpgradeChecks":
            sources.append(MODELS / "KoreanSpeechTranscriber.swift")
            sources.append(ROOT / "OhmSweetOhm/Core/Services/DiaryFlowAudit.swift")
        binary = Path(directory) / name
        subprocess.run([
            "swiftc", "-module-cache-path", "/tmp/oso-swift-module-cache",
            "-target", "arm64-apple-macos26.0", *map(str, sources),
            str(ROOT / f"Support/Tests/{name}.swift"), "-o", str(binary),
        ], check=True)
        subprocess.run([str(binary)], check=True, timeout=30)
