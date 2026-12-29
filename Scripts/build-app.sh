#!/bin/bash
# Assembles IonCapture.app from the SwiftPM build.
# Usage: Scripts/build-app.sh [debug|release] [universal]
#   universal: build for arm64 + x86_64 (for distribution)
set -euo pipefail

cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

CONFIG="${1:-release}"
VARIANT="${2:-native}"
APP_DIR="build/IonCapture.app"

ARCH_FLAGS=()
if [[ "${VARIANT}" == "universal" ]]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "==> swift build -c ${CONFIG} (${VARIANT})"
swift build -c "${CONFIG}" "${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}"
BIN_PATH="$(swift build -c "${CONFIG}" "${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}" --show-bin-path)"

echo "==> Assembling ${APP_DIR}"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"
cp "${BIN_PATH}/IonCapture" "${APP_DIR}/Contents/MacOS/IonCapture"
cp Resources/Info.plist "${APP_DIR}/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "${APP_DIR}/Contents/Resources/AppIcon.icns"
fi
if [[ -f Resources/MenuBarIcon.tiff ]]; then
    cp Resources/MenuBarIcon.tiff "${APP_DIR}/Contents/Resources/MenuBarIcon.tiff"
fi

# KeyboardShortcuts ships a resource bundle the binary looks up at runtime.
KS_BUNDLE="${BIN_PATH}/KeyboardShortcuts_KeyboardShortcuts.bundle"
if [[ -d "${KS_BUNDLE}" ]]; then
    cp -R "${KS_BUNDLE}" "${APP_DIR}/Contents/Resources/"
fi

# Sparkle, the updater. Headers are build-time only, and the XPC services are
# only used by sandboxed apps.
SPARKLE="${APP_DIR}/Contents/Frameworks/Sparkle.framework"
mkdir -p "${APP_DIR}/Contents/Frameworks"
ditto "${BIN_PATH}/Sparkle.framework" "${SPARKLE}"
for unused in Headers PrivateHeaders Modules XPCServices; do
    rm -rf "${SPARKLE:?}/${unused}" "${SPARKLE:?}/Versions/Current/${unused}"
done

# Prefer Developer ID (distributable), then Apple Development (local TCC
# stability), then ad-hoc. Override with IONCAPTURE_SIGN_ID.
IDENTITY="${IONCAPTURE_SIGN_ID:-}"
if [[ -z "${IDENTITY}" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Developer ID Application/ {print $2; exit}')"
fi
if [[ -z "${IDENTITY}" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Apple Development/ {print $2; exit}')"
fi
SIGN_FLAGS=(--force --options runtime)
if [[ -z "${IDENTITY}" || "${IDENTITY}" == "-" ]]; then
    IDENTITY="-"
    # The hardened runtime only loads frameworks signed by the same team, and
    # an ad-hoc signature has no team, so Sparkle would be refused at launch.
    SIGN_FLAGS=(--force)
    echo "==> No signing identity found; using ad-hoc signature."
    echo "    Note: macOS may ask you to re-grant Screen Recording after rebuilds."
elif [[ "${IDENTITY}" == Developer\ ID* ]]; then
    # Secure timestamp is required for notarization.
    SIGN_FLAGS+=(--timestamp)
fi

echo "==> codesign (${IDENTITY})"
# Inside out: a signature covers the nested code that is already signed.
for nested in "Versions/Current/Autoupdate" "Versions/Current/Updater.app" ""; do
    codesign "${SIGN_FLAGS[@]}" --sign "${IDENTITY}" "${SPARKLE}${nested:+/${nested}}"
done
codesign "${SIGN_FLAGS[@]}" --entitlements Resources/IonCapture.entitlements \
    --sign "${IDENTITY}" "${APP_DIR}"
codesign --verify --deep --strict "${APP_DIR}"

echo "==> Done: ${APP_DIR}"
