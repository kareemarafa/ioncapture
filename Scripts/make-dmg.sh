#!/bin/bash
# Builds a distributable IonCapture DMG (universal binary, drag-to-Applications
# layout). Output: build/IonCapture-<version>.dmg
#
# Signing/notarization:
# - With a "Developer ID Application" certificate in the keychain, the app and
#   DMG are signed with it, and — if IONCAPTURE_NOTARY_PROFILE names a stored
#   `xcrun notarytool store-credentials` profile — the DMG is notarized and
#   stapled, so downloads open with no warnings.
# - Without one (Apple Development / ad-hoc), the DMG still works everywhere,
#   but users must right-click the app → Open the first time (Gatekeeper).
set -euo pipefail

cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
DMG="build/IonCapture-${VERSION}.dmg"
STAGING="build/dmg-staging"

Scripts/build-app.sh release universal

echo "==> Staging DMG contents"
rm -rf "${STAGING}" "${DMG}"
mkdir -p "${STAGING}"
cp -R build/IonCapture.app "${STAGING}/IonCapture.app"
ln -s /Applications "${STAGING}/Applications"

DEV_ID="$(security find-identity -v -p codesigning 2>/dev/null \
    | awk -F'"' '/Developer ID Application/ {print $2; exit}')"

if [[ -z "${DEV_ID}" ]]; then
    cat > "${STAGING}/READ ME FIRST.txt" <<'EOF'
IonCapture — install instructions

1. Drag IonCapture.app into the Applications folder.
2. First launch: RIGHT-CLICK (or Control-click) IonCapture.app and choose
   "Open", then confirm. (This build is not notarized by Apple, so a normal
   double-click is blocked the first time.)
3. Grant Screen Recording access when asked:
   System Settings → Privacy & Security → Screen & System Audio Recording,
   then relaunch the app.

IonCapture is fully local: no network access, no accounts, no analytics.
EOF
fi

echo "==> Creating ${DMG}"
hdiutil create -volname "IonCapture ${VERSION}" -srcfolder "${STAGING}" \
    -ov -format UDZO "${DMG}" >/dev/null
rm -rf "${STAGING}"

if [[ -n "${DEV_ID}" ]]; then
    echo "==> Signing DMG (${DEV_ID})"
    codesign --force --timestamp --sign "${DEV_ID}" "${DMG}"
    if [[ -n "${IONCAPTURE_NOTARY_PROFILE:-}" ]]; then
        echo "==> Notarizing (profile: ${IONCAPTURE_NOTARY_PROFILE})"
        xcrun notarytool submit "${DMG}" \
            --keychain-profile "${IONCAPTURE_NOTARY_PROFILE}" --wait
        xcrun stapler staple "${DMG}"
        echo "==> Notarized and stapled."
    else
        echo "==> Skipping notarization (set IONCAPTURE_NOTARY_PROFILE to enable)."
    fi
else
    echo "==> No Developer ID certificate — DMG is unsigned."
    echo "    Users must right-click → Open on first launch (instructions"
    echo "    are included in the DMG). For warning-free installs, join the"
    echo "    Apple Developer Program and create a Developer ID certificate."
fi

echo "==> Done: ${DMG}"
du -h "${DMG}" | awk '{print "    size: " $1}'
