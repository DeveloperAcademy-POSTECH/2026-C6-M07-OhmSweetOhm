#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$repo_root"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
care_test_dir="$(mktemp -d /tmp/oso-care-checks.XXXXXX)"
trap 'rm -rf "$care_test_dir"' EXIT
compiler_flags=(-D DEBUG -module-cache-path /tmp/oso-swift-module-cache -target arm64-apple-macos26.0)

eye_sources=(
    OhmSweetOhm/Core/Domain/Emotion.swift
    OhmSweetOhm/Core/Domain/CharacterAction.swift
    OhmSweetOhm/Core/Domain/ListeningReaction.swift
    OhmSweetOhm/attachedMode/Eyes/Models/EmotionConversation.swift
    OhmSweetOhm/attachedMode/Eyes/Models/ListeningCueScheduler.swift
    OhmSweetOhm/attachedMode/Eyes/Models/EmotionVoiceCue.swift
    OhmSweetOhm/attachedMode/Eyes/Models/EyeConfiguration.swift
    OhmSweetOhm/attachedMode/Eyes/Models/EyePose.swift
    OhmSweetOhm/attachedMode/Eyes/Models/EyeMotionSpec.swift
    OhmSweetOhm/attachedMode/Eyes/Models/GazeMotion.swift
    OhmSweetOhm/attachedMode/Eyes/Models/IdleBlinkScheduler.swift
    OhmSweetOhm/attachedMode/Eyes/Models/EmotionPresentationController.swift
)
for test_name in CareExpressionChecks EyeTransitionChecks; do
    xcrun swiftc "${compiler_flags[@]}" "${eye_sources[@]}" \
        "Support/Tests/$test_name.swift" -o "$care_test_dir/$test_name"
    "$care_test_dir/$test_name"
done

xcrun swiftc "${compiler_flags[@]}" \
    OhmSweetOhm/Core/Bluetooth/BluetoothGATT.swift \
    Support/Tests/BluetoothServiceChecks.swift -o "$care_test_dir/bluetooth"
"$care_test_dir/bluetooth"

clang++ -std=c++17 \
    -I Firmware/IntegratedFirmware/components/ble_controller/include \
    Support/Tests/Firmware/CharacterCommandChecks.cpp \
    Firmware/IntegratedFirmware/components/ble_controller/src/BinaryProtocolV1.cpp \
    -o "$care_test_dir/character-command"
"$care_test_dir/character-command"
