#!/bin/bash
set -euo pipefail
package_root="$(cd "$(dirname "$0")/.." && pwd)"
carrot_test_dir="$(mktemp -d /tmp/oso-carrot-check.XXXXXX)"
trap 'rm -rf "$carrot_test_dir"' EXIT
"${CXX:-c++}" -std=c++11 -Wall -Wextra -Werror \
  -I "$package_root/OSO_NFC_Carrot" \
  "$package_root/Validation/CarrotReporterChecks.cpp" -o "$carrot_test_dir/checks"
"$carrot_test_dir/checks"
