#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
arduino_dir="${project_dir}/components/arduino"
arduino_version="4.0.0-RC1"
manifest="${project_dir}/scripts/arduino-component.yml"

install_manifest() {
    cp "${manifest}" "${arduino_dir}/idf_component.yml"
}

if [[ -d "${arduino_dir}" ]]; then
    installed_version="$(git -C "${arduino_dir}" describe --tags --exact-match 2>/dev/null || true)"
    if [[ "${installed_version}" != "${arduino_version}" ]]; then
        echo "Expected Arduino-ESP32 ${arduino_version} in ${arduino_dir}, found ${installed_version:-unknown}." >&2
        exit 1
    fi
    install_manifest
    echo "Arduino-ESP32 ${arduino_version} is already installed."
    exit 0
fi

mkdir -p "${project_dir}/components"
git clone --depth 1 --branch "${arduino_version}" --recurse-submodules --shallow-submodules \
    https://github.com/espressif/arduino-esp32.git "${arduino_dir}"
install_manifest
echo "Arduino-ESP32 ${arduino_version} is ready."
