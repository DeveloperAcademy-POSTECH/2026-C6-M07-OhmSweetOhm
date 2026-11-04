#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
nfc_test_dir="$(mktemp -d /tmp/oso-nfc.XXXXXX)"
trap 'rm -rf "$nfc_test_dir"' EXIT
xcrun swiftc -module-cache-path "$nfc_test_dir/modules" \
  OhmSweetOhm/Core/Domain/Emotion.swift OhmSweetOhm/Core/Domain/Seed.swift OhmSweetOhm/Core/Domain/SnackHistory.swift \
  OhmSweetOhm/Core/Storage/SeedStore.swift OhmSweetOhm/Core/Bluetooth/NFCFeedingProtocol.swift \
  Support/Tests/NFCFeedingChecks.swift -o "$nfc_test_dir/app"
"$nfc_test_dir/app"
c++ -std=c++17 -Wall -Wextra -Werror \
  -I Firmware/IntegratedFirmware/components/NFC/include \
  Firmware/IntegratedFirmware/components/NFC/tests/ProtocolChecks.cpp -o "$nfc_test_dir/firmware"
"$nfc_test_dir/firmware"
echo 'PASS: firmware NFC packet, READY gate, timeout, exact emotion and duplicate suppression'
c++ -std=c++17 -Wall -Wextra -Werror \
  -I Firmware/IntegratedFirmware/components/NFC/tests/stubs \
  -I Firmware/IntegratedFirmware/components/NFC/include \
  Firmware/IntegratedFirmware/components/NFC/src/NFCReader.cpp \
  Firmware/IntegratedFirmware/components/NFC/tests/ReaderChecks.cpp -o "$nfc_test_dir/reader"
"$nfc_test_dir/reader"
echo 'PASS: PN532 initialization, frame checksum, held tag, removal/re-read and I2C error stop (mock transport)'
