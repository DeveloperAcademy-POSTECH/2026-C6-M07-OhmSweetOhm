#!/bin/zsh
set -eu
project_dir="${0:A:h:h}"
app_dir="$project_dir/YangpacaHome"
checks_dir="$project_dir/Checks"
build_dir=$(mktemp -d /private/tmp/yangpaca-checks.XXXXXX)
trap 'rm -rf "$build_dir"' EXIT
python3 "$checks_dir/validate_assets.py"
for check in CharacterBehavior CabinetCalendar MemoryPresentation; do
    sources=("$app_dir/Memories/MemoryStore.swift")
    if [[ "$check" = CharacterBehavior ]]; then
        sources=("$app_dir/Home/CharacterBehavior.swift")
    elif [[ "$check" = CabinetCalendar ]]; then
        sources+=("$app_dir/Memories/CabinetCalendar.swift")
    fi
    xcrun swiftc -D DEBUG -parse-as-library -module-cache-path "$build_dir/cache" \
        "${sources[@]}" "$checks_dir/${check}Checks.swift" -o "$build_dir/$check"
    "$build_dir/$check"
done
