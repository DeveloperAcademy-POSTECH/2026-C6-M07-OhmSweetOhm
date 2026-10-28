#!/usr/bin/env python3
"""Compile and run offline listening and existing interaction regressions on macOS."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "OhmSweetOhm/Features/Eyes/Models"
SOURCES = list((ROOT / "OhmSweetOhm/Core/Domain").glob("*.swift")) + [
    ROOT / "OhmSweetOhm/Core/Bluetooth/OSOBinaryProtocolV1.swift",
    ROOT / "OhmSweetOhm/Core/Storage/OSOAppPreferences.swift",
] + [MODELS / f"{name}.swift" for name in (
    "OSOEmotionDecisionGate", "OSOEmotionConversation",
    "OSOEmotionIntelligenceController", "OSOSpeechUtteranceBuffer", "OSOEmotionAgreementRule",
    "OSOEyeConfiguration", "OSOEyePose", "OSOEyeMotionSpec", "OSOGazeMotion",
    "OSOIdleBlinkScheduler", "OSOEmotionPresentationController", "OSOVoiceActivityDetector",
    "OSOEmotionVoiceCue", "OSOListeningCueScheduler",
)]
CHECKS = (
    "InteractionRoutingChecks", "FistGestureChecks",
    "StreamingListeningChecks", "StoryListeningChecks", "EmotionIntelligenceChecks",
    "EmotionAgreementChecks", "ConversationEyeChecks", "EyeMotionChecks",
    "EyeTransitionChecks", "EyeExpressionChecks", "LivingInteractionChecks", "EmotionVoiceChecks",
)


def check(name):
    with tempfile.TemporaryDirectory(prefix=f"oso-{name}-") as directory:
        binary = Path(directory) / name
        extra_sources = [MODELS / f"{item}.swift" for item in (
            "OSOGreetingInteractionController", "OSOHandTrackingTarget", "OSOFistGestureRule", "OSOShakeDetector"
        )] if name == "InteractionRoutingChecks" else []
        if name == "FistGestureChecks":
            extra_sources = [MODELS / "OSOHandTrackingTarget.swift", MODELS / "OSOFistGestureRule.swift"]
        result = subprocess.run([
            "swiftc", "-module-cache-path", "/tmp/oso-swift-module-cache",
            "-target", "arm64-apple-macos26.0", *map(str, SOURCES + extra_sources),
            str(ROOT / f"Support/Tests/{name}.swift"), "-o", str(binary),
        ], cwd=ROOT, capture_output=True, text=True)
        if result.returncode == 0:
            result = subprocess.run([str(binary)], cwd=ROOT, capture_output=True, text=True, timeout=90)
        print(f"{'PASS' if result.returncode == 0 else 'FAIL'}: {name}", flush=True)
        if result.returncode:
            print(result.stdout + result.stderr, flush=True)
        return result.returncode == 0


if __name__ == "__main__":
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(check, CHECKS))
    raise SystemExit(0 if all(results) else 1)
