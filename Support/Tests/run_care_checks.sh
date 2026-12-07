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
    OhmSweetOhm/AttachedMode/Eyes/Models/Speech/EmotionConversation.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Speech/ListeningCueScheduler.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Audio/EmotionVoiceCue.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/EyeConfiguration.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/EyePose.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/EyeMotionSpec.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/GazeMotion.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/IdleBlinkScheduler.swift
    OhmSweetOhm/AttachedMode/Eyes/Models/Eyes/EmotionPresentationController.swift
)
for test_name in CareExpressionChecks EyeTransitionChecks WakeUpChecks; do
    xcrun swiftc "${compiler_flags[@]}" "${eye_sources[@]}" \
        "Support/Tests/$test_name.swift" -o "$care_test_dir/$test_name"
    "$care_test_dir/$test_name"
done

xcrun swiftc "${compiler_flags[@]}" "${eye_sources[@]}" \
    OhmSweetOhm/Core/Bluetooth/BinaryProtocolV1.swift \
    Support/Tests/NodExpressionChecks.swift -o "$care_test_dir/nod"
"$care_test_dir/nod"

xcrun swiftc "${compiler_flags[@]}" \
    OhmSweetOhm/Core/Bluetooth/BluetoothGATT.swift \
    Support/Tests/BluetoothServiceChecks.swift -o "$care_test_dir/bluetooth"
"$care_test_dir/bluetooth"

clang++ -std=c++17 \
    -I Firmware/IntegratedFirmware/components/ble_controller/include \
    -I Firmware/IntegratedFirmware/components/character_motion/include \
    Support/Tests/Firmware/CharacterCommandChecks.cpp \
    Firmware/IntegratedFirmware/components/ble_controller/src/BinaryProtocolV1.cpp \
    -o "$care_test_dir/character-command"
"$care_test_dir/character-command"
