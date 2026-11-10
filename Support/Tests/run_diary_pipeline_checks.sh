#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
test_dir="$(mktemp -d /tmp/oso-pipeline.XXXXXX)"
trap 'rm -rf "$test_dir"' EXIT
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path /tmp/oso-swift-module-cache \
  OhmSweetOhm/Core/Domain/Emotion.swift \
  OhmSweetOhm/Core/Domain/DiaryModelFailure.swift \
  OhmSweetOhm/Core/Domain/Seed.swift \
  OhmSweetOhm/Core/Domain/AttachedObservationTranscript.swift \
  OhmSweetOhm/Core/Domain/ObservationInteractionNarration.swift \
  OhmSweetOhm/Core/Domain/ObservationDiaryComposition.swift \
  OhmSweetOhm/Core/Domain/DiarySpeechPreparation.swift \
  OhmSweetOhm/Core/Domain/DiarySessionText.swift \
  OhmSweetOhm/Core/Domain/DiaryReactionPrompt.swift \
  OhmSweetOhm/Core/Services/DiaryFlowAudit.swift \
  OhmSweetOhm/Core/Services/DiaryGenerationPipeline.swift \
  Support/Tests/DiaryPipelineChecks.swift -o "$test_dir/checks"
"$test_dir/checks"
