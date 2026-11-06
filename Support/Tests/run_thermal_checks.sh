#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$repo_root"
thermal_test_dir="$(mktemp -d /tmp/oso-thermal-checks.XXXXXX)"
trap 'rm -rf "$thermal_test_dir"' EXIT
flags=(-O -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0)

check() {
    local test_name="$1"
    shift
    xcrun swiftc "${flags[@]}" "$@" "Support/Tests/$test_name.swift" -o "$thermal_test_dir/$test_name"
    "$thermal_test_dir/$test_name"
}

check InteractionWorkloadChecks OhmSweetOhm/Core/Services/InteractionWorkloadBudget.swift
check SpeechAudioInputChecks OhmSweetOhm/AttachedMode/Eyes/Models/Speech/SpeechAudioInput.swift
check GardenWalkingPathChecks OhmSweetOhm/DetachedMode/Features/Home/GardenWalkingPath.swift
check IdleVoiceChecks OhmSweetOhm/AttachedMode/Eyes/Models/Audio/IdleVoiceSchedule.swift
check CameraCoverageChecks OhmSweetOhm/AttachedMode/Eyes/Models/Interaction/CameraCoverageRule.swift

gesture_sources=(
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/GazeMotion.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Interaction/HandTrackingTarget.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Interaction/PersonTrackingTarget.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Interaction/FistGestureRule.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Interaction/OfferhandGestureRule.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Interaction/SurpriseGestureRule.swift
)
for test_name in PersonTrackingChecks FistGestureChecks OfferhandGestureChecks SurpriseGestureChecks; do
    check "$test_name" "${gesture_sources[@]}"
done

garden_sources=(
    OhmSweetOhm/Core/Services/CharacterAssetStore.swift
    OhmSweetOhm/Core/DesignSystem/SceneCameraStyle.swift
    OhmSweetOhm/DetachedMode/Features/Home/GardenAnimationBudget.swift
    OhmSweetOhm/DetachedMode/Features/Home/GardenCameraBounds.swift
    OhmSweetOhm/DetachedMode/Features/Home/GardenWalkingPath.swift
    OhmSweetOhm/DetachedMode/Features/Home/HeldWateringCan.swift
    OhmSweetOhm/DetachedMode/Features/Home/GardenCaretaker.swift
    OhmSweetOhm/DetachedMode/Features/Home/HomeGardenScene.swift
)
for test_name in BambooGroveChecks GardenSceneOwnershipChecks HeldWateringCanChecks; do
    check "$test_name" "${garden_sources[@]}"
done
