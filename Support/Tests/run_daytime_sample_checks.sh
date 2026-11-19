#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
test_dir="$(mktemp -d /tmp/oso-detached-checks.XXXXXX)"
trap 'rm -rf "$test_dir"' EXIT
xcrun swiftc "$@" -module-cache-path "$test_dir/modules" \
  OhmSweetOhm/Core/Domain/Emotion.swift \
  OhmSweetOhm/Core/Domain/Seed.swift \
  OhmSweetOhm/Core/Domain/AttachedObservationTranscript.swift \
  OhmSweetOhm/Core/Domain/ObservationInteractionNarration.swift \
  OhmSweetOhm/Core/Storage/SeedStore.swift \
  OhmSweetOhm/Core/Storage/MemoryStore.swift \
  OhmSweetOhm/Core/Domain/FeedingMemoryContent.swift \
  Support/Tests/DaytimeSampleChecks.swift -o "$test_dir/checks"
"$test_dir/checks"
