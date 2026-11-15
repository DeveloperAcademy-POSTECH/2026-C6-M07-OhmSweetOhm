#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
test_dir="$(mktemp -d /tmp/oso-diary-reliability.XXXXXX)"
trap 'rm -rf "$test_dir"' EXIT
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path "$test_dir/modules" \
  OhmSweetOhm/Core/Domain/DiarySpeechPreparation.swift \
  OhmSweetOhm/Core/Domain/DiaryPerspective.swift \
  OhmSweetOhm/Core/Domain/DiarySessionText.swift \
  OhmSweetOhm/Core/Domain/DiaryReactionPrompt.swift \
  OhmSweetOhm/Core/Services/DiaryGenerationGate.swift \
  Support/Tests/DiaryReliabilityChecks.swift -o "$test_dir/checks"
"$test_dir/checks"
