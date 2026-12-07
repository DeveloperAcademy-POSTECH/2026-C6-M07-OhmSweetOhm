#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
test_dir="$(mktemp -d /tmp/oso-diary-service.XXXXXX)"
trap 'rm -rf "$test_dir"' EXIT
xcrun swiftc -module-cache-path "$test_dir/modules" \
  OhmSweetOhm/Core/Domain/Emotion.swift \
  OhmSweetOhm/Core/Domain/Seed.swift \
  OhmSweetOhm/Core/Domain/AttachedObservationTranscript.swift \
  OhmSweetOhm/Core/Domain/ObservationInteractionNarration.swift \
  OhmSweetOhm/Core/Storage/SeedStore.swift \
  OhmSweetOhm/Core/Storage/MemoryStore.swift \
  OhmSweetOhm/Core/Domain/FeedingMemoryContent.swift \
  OhmSweetOhm/Core/Domain/ObservationDiaryComposition.swift \
  OhmSweetOhm/Core/Services/DiaryFlowAudit.swift \
  OhmSweetOhm/Core/Services/ObservationDiaryService.swift \
  Support/Tests/DiaryServiceChecks.swift -o "$test_dir/checks"
"$test_dir/checks"
