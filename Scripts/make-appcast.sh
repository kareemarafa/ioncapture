#!/bin/bash
# Generates the signed update feed for the DMG built by make-dmg.sh.
# Output: build/appcast.xml. Attach it to the GitHub release with the DMG.
# Usage: Scripts/make-appcast.sh <release-notes.md>
#
# Signs with the "ioncapture" key in the login Keychain. For testing against a
# local server, IONCAPTURE_TEST_FEED=1 enables two overrides:
# IONCAPTURE_SPARKLE_KEY_FILE and IONCAPTURE_DOWNLOAD_URL_PREFIX.
set -euo pipefail

cd "$(dirname "$0")/.."

NOTES="${1:?usage: Scripts/make-appcast.sh <release-notes.md>}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
NAME="IonCapture-${VERSION}"
DMG="build/${NAME}.dmg"
STAGING="build/appcast-staging"
TOOLS=".build/artifacts/sparkle/Sparkle/bin"
REPO_URL="https://github.com/kareemarafa/ioncapture"
URL_PREFIX="${REPO_URL}/releases/download/v${VERSION}/"
KEY_FLAGS=(--account ioncapture)

# Never let a variable left over from testing end up in a real feed.
if [[ "${IONCAPTURE_TEST_FEED:-}" == 1 ]]; then
    URL_PREFIX="${IONCAPTURE_DOWNLOAD_URL_PREFIX:-${URL_PREFIX}}"
    if [[ -n "${IONCAPTURE_SPARKLE_KEY_FILE:-}" ]]; then
        KEY_FLAGS=(--ed-key-file "${IONCAPTURE_SPARKLE_KEY_FILE}")
    fi
elif [[ -n "${IONCAPTURE_SPARKLE_KEY_FILE:-}${IONCAPTURE_DOWNLOAD_URL_PREFIX:-}" ]]; then
    echo "error: test overrides are set without IONCAPTURE_TEST_FEED=1" >&2
    exit 1
fi

for required in "${NOTES}" "${DMG}" "${TOOLS}/generate_appcast"; do
    if [[ ! -e "${required}" ]]; then
        echo "error: ${required} not found (run Scripts/make-dmg.sh first)" >&2
        exit 1
    fi
done

rm -rf "${STAGING}" build/appcast.xml
mkdir -p "${STAGING}"
cp "${DMG}" "${STAGING}/"
cp "${NOTES}" "${STAGING}/${NAME}.md"

echo "==> Generating appcast for ${NAME}"
LOG="$("${TOOLS}/generate_appcast" "${KEY_FLAGS[@]}" \
    --download-url-prefix "${URL_PREFIX}" \
    --link "${REPO_URL}" \
    --embed-release-notes \
    --maximum-deltas 0 \
    "${STAGING}" 2>&1)" || { echo "${LOG}" >&2; exit 1; }
echo "${LOG}"
# The tool only warns when the signing key is not the one the app trusts, but
# installed copies would reject every update from such a feed.
if grep -q '^Warning:' <<<"${LOG}"; then
    echo "error: not publishing a feed with warnings (see above)" >&2
    exit 1
fi

# Both the DMG and the feed itself have to be signed.
for signature in 'sparkle:edSignature="' '^edSignature: '; do
    if ! grep -q "${signature}" "${STAGING}/appcast.xml"; then
        echo "error: the generated feed is not fully signed" >&2
        exit 1
    fi
done

mv "${STAGING}/appcast.xml" build/appcast.xml
rm -rf "${STAGING}"
echo "==> Done: build/appcast.xml"
