#!/bin/bash
# Renders Resources/AppIcon.icns from Scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

swift Scripts/make-icon.swift "${WORK}/icon-1024.png"

ICONSET="${WORK}/AppIcon.iconset"
mkdir -p "${ICONSET}"
for size in 16 32 128 256 512; do
    sips -z "${size}" "${size}" "${WORK}/icon-1024.png" \
        --out "${ICONSET}/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "${double}" "${double}" "${WORK}/icon-1024.png" \
        --out "${ICONSET}/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "${ICONSET}" -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
