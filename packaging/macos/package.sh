#!/usr/bin/env bash
# Builds the macOS arm64 release artifacts for Mateinate on macOS 15+ Apple Silicon:
#   dist/Mateinate-<version>-macos-arm64.zip   zipped Mateinate.app (used by scripts/install.sh)
#   dist/Mateinate-<version>-macos-arm64.dmg   drag-to-Applications disk image
#
# The app is AD-HOC signed only (`codesign --force --sign -`), not Developer ID signed and not
# notarized. No hardened runtime or entitlements are used. `spctl` is expected to reject it;
# scripts/install.sh clears the quarantine attribute for the app it installs.
#
# Requirements: macOS 15+ arm64 runner (`macos-15`), Xcode Command Line Tools, Blood 0.0.26 on
# PATH. Blood's setup-blood action installs the pinned toolchain from package.blood.
#
# Environment:
#   DIST_DIR  output directory (default: <repo>/dist)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VERSION="${1:-${VERSION:-}}"
DIST_DIR="${DIST_DIR:-$REPO_ROOT/dist}"
APP_NAME="Mateinate"
BUNDLE_ID="io.github.tobiasraabe.mateinate"

die() { echo "package.sh: error: $*" >&2; exit 1; }
say() { echo "==> $*"; }

if [ -z "$VERSION" ]; then
    VERSION="$(sed -n 's/^[[:space:]]*version:[[:space:]]*"\([^"]*\)".*/\1/p' "$REPO_ROOT/package.blood" | sed -n '1p')"
fi
printf '%s\n' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "invalid version '$VERSION' (expected X.Y.Z)"
[ "$(uname -s)" = "Darwin" ] || die "must run on macOS"
[ "$(uname -m)" = "arm64" ] || die "must run on Apple Silicon (arm64); macOS builds exist for arm64 only"

for tool in blood sips iconutil codesign ditto hdiutil plutil xcrun; do
    command -v "$tool" >/dev/null 2>&1 || die "required tool '$tool' not found on PATH"
done

OUT_DIR="$REPO_ROOT/out/macos"
if [ -d "$OUT_DIR" ]; then rm -rf "$OUT_DIR"; fi
mkdir -p "$OUT_DIR" "$DIST_DIR"

APP="$OUT_DIR/$APP_NAME.app"
CONTENTS="$APP/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
mkdir -p "$MACOS_DIR" "$RESOURCES"

# ---------------------------------------------------------------------------- binary
say "Building macOS arm64 binary with $(blood --version | sed -n '1p')"
(cd "$REPO_ROOT" && blood build -o "$MACOS_DIR/mateinate")
chmod 0755 "$MACOS_DIR/mateinate"
file "$MACOS_DIR/mateinate"
lipo -verify_arch arm64 "$MACOS_DIR/mateinate"
xcrun vtool -show-build "$MACOS_DIR/mateinate" | tee "$OUT_DIR/build-info.txt"
awk '$1 == "minos" && $2 + 0 <= 15 { ok=1 } END { exit !ok }' "$OUT_DIR/build-info.txt" || die "Binary requires a newer macOS than 15.0"

# ---------------------------------------------------------------------------- Info.plist
# No LSUIElement: Mateinate opens as a normal windowed app with a Dock icon and closes normally.
say "Writing Info.plist (CFBundleIdentifier=$BUNDLE_ID, LSMinimumSystemVersion=15.0)"
cat > "$CONTENTS/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleExecutable</key>
	<string>mateinate</string>
	<key>CFBundleIconFile</key>
	<string>${APP_NAME}.icns</string>
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${VERSION}</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.utilities</string>
	<key>LSMinimumSystemVersion</key>
	<string>15.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string>Copyright (c) 2026 Tobias Raabe</string>
</dict>
</plist>
EOF
plutil -lint "$CONTENTS/Info.plist"
printf 'APPL????' > "$CONTENTS/PkgInfo"

# ---------------------------------------------------------------------------- icon
say "Building ${APP_NAME}.icns from assets/mateinate-512.png"
ICONSET="$OUT_DIR/${APP_NAME}.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
SRC_PNG="$REPO_ROOT/assets/mateinate-512.png"
[ -f "$SRC_PNG" ] || die "missing $SRC_PNG"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$SRC_PNG" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$SRC_PNG" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$RESOURCES/${APP_NAME}.icns"
[ -s "$RESOURCES/${APP_NAME}.icns" ] || die "iconutil did not produce ${APP_NAME}.icns"

# ---------------------------------------------------------------------------- ad-hoc signature
say "Ad-hoc codesigning $APP_NAME.app (no Developer ID, not notarized, no hardened runtime)"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -dv --verbose=4 "$APP" 2>&1 | sed -n '1,25p' || true
if spctl --assess --type execute --verbose=2 "$APP" 2>&1; then
    die "spctl unexpectedly accepted an ad-hoc signed app; expected rejection"
else
    say "spctl rejects the ad-hoc build as expected (Gatekeeper: not notarized)"
fi

# ---------------------------------------------------------------------------- zip
ZIP="$DIST_DIR/Mateinate-$VERSION-macos-arm64.zip"
rm -f "$ZIP"
say "Creating $ZIP (ditto)"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

say "Validating zip"
rm -rf "$OUT_DIR/zipcheck"
mkdir -p "$OUT_DIR/zipcheck"
ditto -x -k "$ZIP" "$OUT_DIR/zipcheck"
codesign --verify --deep --strict "$OUT_DIR/zipcheck/$APP_NAME.app"
[ "$(plutil -extract CFBundleIdentifier raw "$OUT_DIR/zipcheck/$APP_NAME.app/Contents/Info.plist")" = "$BUNDLE_ID" ] || die "zip Info.plist bundle id mismatch"

# ---------------------------------------------------------------------------- dmg
DMG="$DIST_DIR/Mateinate-$VERSION-macos-arm64.dmg"
DMG_STAGE="$OUT_DIR/dmg-stage"
rm -rf "$DMG_STAGE"
mkdir -p "$DMG_STAGE"
ditto "$APP" "$DMG_STAGE/$APP_NAME.app"
ln -s /Applications "$DMG_STAGE/Applications"
rm -f "$DMG"
say "Creating $DMG (hdiutil)"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG"

say "Validating dmg (attach, list, codesign, detach)"
MNT="$OUT_DIR/dmg-mnt"
rm -rf "$MNT"
mkdir -p "$MNT"
hdiutil attach -nobrowse -readonly -mountpoint "$MNT" "$DMG" >/dev/null
cleanup_dmg() { hdiutil detach "$MNT" >/dev/null 2>&1 || true; }
trap cleanup_dmg EXIT
ls -la "$MNT"
[ -d "$MNT/$APP_NAME.app" ] || die "DMG is missing $APP_NAME.app"
[ -L "$MNT/Applications" ] || die "DMG is missing the /Applications symlink"
codesign --verify --deep --strict "$MNT/$APP_NAME.app"
hdiutil detach "$MNT" >/dev/null
trap - EXIT

# ---------------------------------------------------------------------------- summary
say "Artifacts in $DIST_DIR"
for f in "$ZIP" "$DMG"; do
    printf '%s  %s  (%s bytes)\n' "$(shasum -a 256 "$f" | awk '{print $1}')" "$(basename "$f")" "$(wc -c < "$f" | tr -d ' ')"
done
