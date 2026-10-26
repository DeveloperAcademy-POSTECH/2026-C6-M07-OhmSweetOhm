#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$repo_root"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
care_test_dir="$(mktemp -d /tmp/oso-care-checks.XXXXXX)"
trap 'rm -rf "$care_test_dir"' EXIT
compiler_flags=(-D DEBUG -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0)

xcrun swiftc "${compiler_flags[@]}" \
    OhmSweetOhm/Core/Domain/OSOCareState.swift \
    OhmSweetOhm/Core/Storage/OSOCareRepository.swift \
    OhmSweetOhm/Core/State/OSOAlpacaStateStore.swift \
    OhmSweetOhm/Core/Services/OSOInteractionService.swift \
    OhmSweetOhm/Core/Bluetooth/OSOHardwareSnackEvent.swift \
    OhmSweetOhm/Core/Services/OSOHardwareSnackReaction.swift \
    OhmSweetOhm/Features/Detached/OSOFarmLife.swift \
    OhmSweetOhm/Features/Detached/OSOFarmSoundCue.swift \
    OhmSweetOhm/Features/Detached/OSOFarmMeal.swift \
    OhmSweetOhm/Features/Detached/OSOHouseVisit.swift \
    OhmSweetOhm/Features/Detached/OSOHayStackLayout.swift \
    Support/Tests/CareStateChecks.swift -o "$care_test_dir/state"
"$care_test_dir/state"

eye_sources=(
    OhmSweetOhm/Core/Domain/OSOEmotion.swift
    OhmSweetOhm/Features/Eyes/Models/OSOEmotionVoiceCue.swift
    OhmSweetOhm/Features/Eyes/Models/OSOEyeConfiguration.swift
    OhmSweetOhm/Features/Eyes/Models/OSOEyePose.swift
    OhmSweetOhm/Features/Eyes/Models/OSOEyeMotionSpec.swift
    OhmSweetOhm/Features/Eyes/Models/OSOGazeMotion.swift
    OhmSweetOhm/Features/Eyes/Models/OSOIdleBlinkScheduler.swift
    OhmSweetOhm/Features/Eyes/Models/OSOEmotionPresentationController.swift
)
for test_name in CareExpressionChecks EyeTransitionChecks; do
    xcrun swiftc "${compiler_flags[@]}" "${eye_sources[@]}" \
        "Support/Tests/$test_name.swift" -o "$care_test_dir/$test_name"
    "$care_test_dir/$test_name"
done

xcrun swiftc "${compiler_flags[@]}" \
    OhmSweetOhm/Core/Bluetooth/OSOBluetoothGATT.swift \
    Support/Tests/BluetoothServiceChecks.swift -o "$care_test_dir/bluetooth"
"$care_test_dir/bluetooth"
