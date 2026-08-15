#!/bin/bash
# Assembles IonCapture.app from the SwiftPM build.
# Usage: Scripts/build-app.sh [debug|release]   (default: release)
set -euo pipefail

cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

CONFIG="${1:-release}"
APP_DIR="build/IonCapture.app"

echo "==> swift build -c ${CONFIG}"
swift build -c "${CONFIG}"

echo "==> Assembling ${APP_DIR}"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"
cp ".build/${CONFIG}/IonCapture" "${APP_DIR}/Contents/MacOS/IonCapture"
cp Resources/Info.plist "${APP_DIR}/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "${APP_DIR}/Contents/Resources/AppIcon.icns"
fi

# KeyboardShortcuts ships a resource bundle the binary looks up at runtime.
KS_BUNDLE=".build/${CONFIG}/KeyboardShortcuts_KeyboardShortcuts.bundle"
if [[ -d "${KS_BUNDLE}" ]]; then
    cp -R "${KS_BUNDLE}" "${APP_DIR}/Contents/Resources/"
fi

# Prefer a real identity so the Screen Recording TCC grant survives rebuilds;
# fall back to ad-hoc. Override with IONCAPTURE_SIGN_ID.
IDENTITY="${IONCAPTURE_SIGN_ID:-}"
if [[ -z "${IDENTITY}" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Apple Development/ {print $2; exit}')"
fi
if [[ -z "${IDENTITY}" ]]; then
    IDENTITY="-"
    echo "==> No signing identity found; using ad-hoc signature."
    echo "    Note: macOS may ask you to re-grant Screen Recording after rebuilds."
fi

# Hardened runtime blocks DYLD injection into a process that holds Screen
# Recording access — without it, injected code could exfiltrate captures.
echo "==> codesign (${IDENTITY}, hardened runtime)"
codesign --force --options runtime \
    --entitlements Resources/IonCapture.entitlements \
    --sign "${IDENTITY}" "${APP_DIR}"

echo "==> Done: ${APP_DIR}"
