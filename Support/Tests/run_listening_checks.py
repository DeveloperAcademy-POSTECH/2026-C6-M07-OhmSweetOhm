#!/usr/bin/env python3
"""Compile and run offline listening and existing interaction regressions on macOS."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "OhmSweetOhm/AttachedMode/Eyes/Models"
MODEL_SOURCES = {path.stem: path for path in MODELS.rglob("*.swift")}
SOURCES = list((ROOT / "OhmSweetOhm/Core/Domain").glob("*.swift")) + [
    ROOT / "OhmSweetOhm/Core/Bluetooth/BinaryProtocolV1.swift",
    ROOT / "OhmSweetOhm/Core/Storage/AppPreferences.swift",
    ROOT / "OhmSweetOhm/Core/Storage/SeedStore.swift",
] + [MODEL_SOURCES[name] for name in (
    "IdleVoiceSchedule", "EmotionContext", "EmotionDecisionGate", "EmotionConversation",
    "EmotionIntelligenceController", "SpeechUtteranceBuffer", "EmotionAgreementRule",
    "EyeConfiguration", "EyePose", "EyeMotionSpec", "GazeMotion",
    "IdleBlinkScheduler", "EmotionPresentationController", "VoiceActivityDetector",
    "EmotionVoiceCue", "ListeningCueScheduler",
)]
CHECKS = (
    "NameCallRecognitionChecks", "AttachedOnboardingChecks", "AttachedWishChecks",
    "AttachedObservationChecks", "ObservationDiaryCompositionChecks", "ObservationInteractionNarrationChecks", "ObservationDiaryReviewChecks",
    "SnackHistoryChecks",
    "InteractionRewardChecks",
    "SeedStoreChecks",
    "IdleVoiceChecks", "AppleContextChecks", "SpeechCompletionChecks", "LocalEmotionChecks", "InteractionRoutingChecks", "FistGestureChecks", "OfferhandGestureChecks", "SurpriseGestureChecks",
    "NodExpressionChecks", "StreamingListeningChecks", "SpeechEyeChecks", "StoryListeningChecks", "EmotionIntelligenceChecks",
    "EmotionAgreementChecks", "ConversationEyeChecks", "EyeMotionChecks",
    "EyeTransitionChecks", "EyeExpressionChecks", "LivingInteractionChecks", "EmotionVoiceChecks",
)


def check(name):
    with tempfile.TemporaryDirectory(prefix=f"oso-{name}-") as directory:
        binary = Path(directory) / name
        extra_sources = [MODEL_SOURCES[item] for item in (
            "GreetingInteractionController", "HandTrackingTarget", "FistGestureRule", "OfferhandGestureRule", "SurpriseGestureRule", "ShakeDetector"
        )] if name == "InteractionRoutingChecks" else []
        if name == "AttachedOnboardingChecks":
            extra_sources = [MODEL_SOURCES["GreetingRule"], ROOT / "OhmSweetOhm/DetachedMode/Features/Onboarding/AttachedOnboardingProgress.swift"]
        if name == "AttachedWishChecks":
            extra_sources = [ROOT / "OhmSweetOhm/DetachedMode/Features/Wishlist/AttachedWishProgress.swift"]
        if name in ("FistGestureChecks", "OfferhandGestureChecks", "SurpriseGestureChecks"):
            extra_sources = [MODEL_SOURCES["HandTrackingTarget"], MODEL_SOURCES["FistGestureRule"], MODEL_SOURCES["OfferhandGestureRule"], MODEL_SOURCES["SurpriseGestureRule"]]
        if name == "SeedStoreChecks":
            extra_sources = [ROOT / "OhmSweetOhm/DetachedMode/Features/Refrigerator/FeedingMemoryContent.swift"]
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
