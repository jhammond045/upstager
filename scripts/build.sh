#!/bin/bash
# Build Upstager.app and install it to ~/Applications (or $UPSTAGER_APP). Needs macOS and the
# Swift toolchain (Command Line Tools are enough). Build products go to ~/.cache/upstager/build.
#
#   UPSTAGER_APP=path         where to put the app
#   UPSTAGER_UNIVERSAL=1      build for Apple silicon and Intel (one binary for both)
#   UPSTAGER_VERSION=1.2.3    stamp this version into the app
#   UPSTAGER_ADHOC=1          sign ad hoc even if the local signing identity exists (releases)
set -euo pipefail
cd "$(dirname "$0")/.."

SCRATCH="${UPSTAGER_SCRATCH:-$HOME/.cache/upstager/build}"
APP="${UPSTAGER_APP:-$HOME/Applications/Upstager.app}"
# A stable signing identity keeps the Screen Recording permission across rebuilds.
# Without one the app is signed ad hoc, and macOS asks again after every build.
SIGN_ID="${UPSTAGER_SIGN_ID:-Upstager Local Signing}"
KEYCHAIN="$HOME/Library/Keychains/upstager-signing.keychain-db"

if [ "${UPSTAGER_UNIVERSAL:-0}" = 1 ]; then
    # One build per architecture, joined with lipo: works without Xcode.
    SLICES=()
    for arch in arm64 x86_64; do
        args=(-c release --scratch-path "$SCRATCH-$arch" --triple "$arch-apple-macosx14.0")
        swift build "${args[@]}"
        SLICES+=("$(swift build "${args[@]}" --show-bin-path)/Upstager")
    done
    BIN="$SCRATCH/Upstager-universal"
    mkdir -p "$SCRATCH"
    lipo -create "${SLICES[@]}" -output "$BIN"
else
    swift build -c release --scratch-path "$SCRATCH"
    BIN="$(swift build -c release --scratch-path "$SCRATCH" --show-bin-path)/Upstager"
fi

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Upstager"
cp docs/feedback-id.txt "$APP/Contents/Resources/feedback-id.txt"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -n "${UPSTAGER_VERSION:-}" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $UPSTAGER_VERSION" "$APP/Contents/Info.plist"
    # The build number must be numbers and dots: 1.2.3-beta.1 → 1.2.3
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${UPSTAGER_VERSION%%-*}" "$APP/Contents/Info.plist"
fi

# App icon and menu-bar glyphs, if the branding has been made.
BRAND=Resources/Branding/png
if [ -f "$BRAND/icon_1024.png" ]; then
    ICONSET="$SCRATCH/AppIcon.iconset"
    rm -rf "$ICONSET"; mkdir -p "$ICONSET"
    for size in 16 32 128 256 512; do
        cp "$BRAND/icon_${size}.png" "$ICONSET/icon_${size}x${size}.png" 2>/dev/null \
            || sips -z $size $size "$BRAND/icon_1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        cp "$BRAND/icon_${double}.png" "$ICONSET/icon_${size}x${size}@2x.png" 2>/dev/null \
            || sips -z $double $double "$BRAND/icon_1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
fi
for glyph in menubar menubar-live; do
    for suffix in "" "@2x"; do
        [ -f "$BRAND/$glyph$suffix.png" ] && cp "$BRAND/$glyph$suffix.png" "$APP/Contents/Resources/"
    done
done

if [ "${UPSTAGER_ADHOC:-0}" != 1 ] && [ -f "$KEYCHAIN" ] && security find-certificate -c "$SIGN_ID" "$KEYCHAIN" >/dev/null 2>&1; then
    security unlock-keychain -p upstager "$KEYCHAIN"
    codesign --force --keychain "$KEYCHAIN" --sign "$SIGN_ID" --identifier io.github.jhammond045.upstager "$APP"
    echo "signed with \"$SIGN_ID\""
else
    codesign --force --sign - --identifier io.github.jhammond045.upstager "$APP"
    echo "signed ad hoc (run scripts/make-signing-identity.sh once to stop re-granting permission)"
fi
echo "installed $APP"
