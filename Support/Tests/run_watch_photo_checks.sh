#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
check_dir=$(mktemp -d /tmp/oso-watch-photo.XXXXXX)
trap 'rm -rf "$check_dir"' EXIT
# Keep the actual model; replace only unavailable watchOS frameworks with the
# transport doubles in the harness, so state and reply handling are production code.
sed '/^import WatchKit$/d; /^@preconcurrency import WatchConnectivity$/d' \
  YangpacaRemoteWatch/WatchRemoteModel.swift > "$check_dir/WatchRemoteModel.swift"
xcrun swiftc -module-cache-path /tmp/oso-swift-module-cache \
  OhmSweetOhm/Core/Domain/Emotion.swift \
  OhmSweetOhm/Core/Domain/CharacterAction.swift \
  OhmSweetOhm/Core/Remote/ShowcaseCommand.swift \
  "$check_dir/WatchRemoteModel.swift" Support/Tests/WatchRemotePhotoChecks.swift \
  -o "$check_dir/checks"
"$check_dir/checks"

xcrun swiftc -module-cache-path /tmp/oso-swift-module-cache \
  OhmSweetOhm/Core/Remote/WatchModeRouting.swift Support/Tests/WatchModeRoutingChecks.swift \
  -o "$check_dir/mode-routes"
"$check_dir/mode-routes"
