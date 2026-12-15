#!/bin/bash
# Build a release: a universal, ad-hoc-signed Upstager.app, packaged as a zip and a disk image,
# with SHA-256 checksums. Used by .github/workflows/release.yml; runs the same way locally.
#
#   scripts/package.sh 0.2.0        → dist/Upstager-0.2.0.zip, .dmg, SHA256SUMS.txt
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"
VERSION="${VERSION#v}"
DIST="${UPSTAGER_DIST:-dist}"
rm -rf "$DIST"
mkdir -p "$DIST"
APP="$DIST/Upstager.app"

UPSTAGER_APP="$APP" UPSTAGER_UNIVERSAL=1 UPSTAGER_ADHOC=1 UPSTAGER_VERSION="$VERSION" scripts/build.sh

echo "checking the app"
lipo -info "$APP/Contents/MacOS/Upstager"
codesign --verify --deep --strict "$APP"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

ZIP="$DIST/Upstager-$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

# A disk image with the app and a shortcut to /Applications to drag it onto.
STAGING="$DIST/dmg"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -quiet -volname "Upstager $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DIST/Upstager-$VERSION.dmg"
rm -rf "$STAGING" "$APP"

(cd "$DIST" && shasum -a 256 Upstager-"$VERSION".* > SHA256SUMS.txt)
echo "packaged:"
ls -lh "$DIST"
cat "$DIST/SHA256SUMS.txt"
