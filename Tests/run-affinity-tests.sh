#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/oso-affinity-tests.XXXXXX")
trap 'rm -rf "$test_dir"' EXIT
xcrun swiftc -D DEBUG -module-cache-path "$test_dir/module-cache" \
    FeatureListTest/Affinity/AffinityModels.swift \
    FeatureListTest/Affinity/AffinityEngine.swift \
    FeatureListTest/Affinity/AffinityPersistence.swift \
    FeatureListTest/Affinity/AffinityStore.swift \
    Tests/AffinityTests.swift -o "$test_dir/affinity-tests"
"$test_dir/affinity-tests"
