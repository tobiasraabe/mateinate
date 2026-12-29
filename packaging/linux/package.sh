#!/usr/bin/env bash
# Builds the Linux x64 release artifacts for Mateinate (unsigned):
#   dist/Mateinate-<version>-linux-x64.tar.gz    portable tree: launcher, bin/mateinate,
#                                                lib/libwgpu_native.so, .desktop, 512px icon
#   dist/Mateinate-<version>-linux-x64.AppImage  single-file app (needs APPIMAGETOOL)
#   dist/Mateinate-<version>-linux-x64.deb       Debian/Ubuntu package (needs NFPM)
#
# Intended to run on Ubuntu 22.04 (glibc 2.35) with the real pkg/ui build dependencies and
# wgpu-native v29. In CI, packaging/linux/ci-build-ubuntu22.sh prepares an ubuntu:22.04 container
# and calls this script. See README.md for the resulting runtime baseline.
#
# Environment:
#   WGPU_NATIVE_PREFIX  prefix holding include/webgpu/*.h and lib/libwgpu_native.so (default: /usr/local)
#   BLOOD_CC            compiler wrapper for pkg/ui (default: packaging/linux/wgpu-clang)
#   APPIMAGETOOL        path to appimagetool; required when REQUIRE_PACKAGES=1
#   NFPM                path to nfpm; required when REQUIRE_PACKAGES=1
#   DIST_DIR            output directory (default: <repo>/dist)
#   REQUIRE_PACKAGES=1  error out when appimagetool or nfpm is missing instead of skipping formats
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VERSION="${1:-${VERSION:-}}"
DIST_DIR="${DIST_DIR:-$REPO_ROOT/dist}"
WGPU_NATIVE_PREFIX="${WGPU_NATIVE_PREFIX:-/usr/local}"
BLOOD_CC="${BLOOD_CC:-$SCRIPT_DIR/wgpu-clang}"
REQUIRE_PACKAGES="${REQUIRE_PACKAGES:-0}"

die() { echo "package.sh: error: $*" >&2; exit 1; }
say() { echo "==> $*"; }

if [ -z "$VERSION" ]; then
    VERSION="$(sed -n 's/^[[:space:]]*version:[[:space:]]*"\([^"]*\)".*/\1/p' "$REPO_ROOT/package.blood" | sed -n '1p')"
fi
printf '%s\n' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "invalid version '$VERSION' (expected X.Y.Z)"

[ "$(uname -s)" = "Linux" ] || die "must run on Linux"
[ "$(uname -m)" = "x86_64" ] || die "must run on x86_64"

[ -f "$WGPU_NATIVE_PREFIX/include/webgpu/webgpu.h" ] || die "missing $WGPU_NATIVE_PREFIX/include/webgpu/webgpu.h (set WGPU_NATIVE_PREFIX)"
[ -f "$WGPU_NATIVE_PREFIX/include/webgpu/wgpu.h" ] || die "missing $WGPU_NATIVE_PREFIX/include/webgpu/wgpu.h"
[ -f "$WGPU_NATIVE_PREFIX/lib/libwgpu_native.so" ] || die "missing $WGPU_NATIVE_PREFIX/lib/libwgpu_native.so"
[ -x "$BLOOD_CC" ] || die "BLOOD_CC wrapper '$BLOOD_CC' is not executable"
export WGPU_NATIVE_PREFIX BLOOD_CC

OUT_DIR="$REPO_ROOT/out/linux"
if [ -d "$OUT_DIR" ]; then rm -rf "$OUT_DIR"; fi
mkdir -p "$OUT_DIR" "$DIST_DIR"

TOP="Mateinate-$VERSION-linux-x64"
BIN="$OUT_DIR/mateinate"
TARBALL="$DIST_DIR/$TOP.tar.gz"
APPIMAGE="$DIST_DIR/$TOP.AppImage"
DEB="$DIST_DIR/$TOP.deb"

# ---------------------------------------------------------------------------- build
say "Building Linux binary (BLOOD_CC=$BLOOD_CC, WGPU_NATIVE_PREFIX=$WGPU_NATIVE_PREFIX)"
if ! (cd "$REPO_ROOT" && blood build -o "$BIN"); then
    die "blood build failed"
fi
[ -x "$BIN" ] || die "blood build did not produce $BIN"

# ---------------------------------------------------------------------------- ELF checks
say "Inspecting $BIN (readelf -d)"
READELF_D="$(readelf -d "$BIN")"
NEEDED="$(printf '%s\n' "$READELF_D" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')"
RUNPATH="$(printf '%s\n' "$READELF_D" | sed -n 's/.*(RUNPATH).*\[\(.*\)\]/\1/p')"
printf '%s\n' "$READELF_D" | grep -E 'NEEDED|RPATH|RUNPATH' || true

require_needed() {
    printf '%s\n' "$NEEDED" | grep -qxF "$1" || die "$BIN does not link $1 (headless-only build? check UI deps / BLOOD_CC wrapper)"
}
# These prove the real desktop renderer is compiled in, not the headless stub host.
require_needed libwgpu_native.so
require_needed libwayland-client.so.0
require_needed libxkbcommon.so.0
require_needed libxcb.so.1
require_needed libharfbuzz.so.0
require_needed libfreetype.so.6
require_needed libfontconfig.so.1

case "$RUNPATH" in
    *'$ORIGIN/../lib'*) ;;
    *) die "$BIN RUNPATH '$RUNPATH' lacks \$ORIGIN/../lib; it would only find a system wgpu-native" ;;
esac
case "$RUNPATH" in
    '$ORIGIN/../lib'|'$ORIGIN/../lib:'*) ;;
    *) echo "NOTE: RUNPATH is '$RUNPATH' (\$ORIGIN/../lib is not first; launchers also prepend LD_LIBRARY_PATH)" ;;
esac

# ldd run with LD_LIBRARY_PATH pointing at the private wgpu-native simulates the packaged layout
# (bin/mateinate + ../lib/libwgpu_native.so) and proves every runtime library resolves.
say "Resolved shared libraries (ldd, with LD_LIBRARY_PATH=$WGPU_NATIVE_PREFIX/lib)"
LDD_OUT="$(LD_LIBRARY_PATH="$WGPU_NATIVE_PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$BIN")" || die "ldd failed for $BIN"
printf '%s\n' "$LDD_OUT"
if printf '%s\n' "$LDD_OUT" | grep -q 'not found'; then
    die "$BIN has unresolved shared libraries (see ldd output above)"
fi
if ! printf '%s\n' "$LDD_OUT" | grep -qF "libwgpu_native.so => $WGPU_NATIVE_PREFIX/lib/libwgpu_native.so"; then
    die "$BIN does not resolve libwgpu_native.so from the bundled $WGPU_NATIVE_PREFIX/lib copy"
fi

# ---------------------------------------------------------------------------- tar.gz
say "Staging portable tree $TOP/"
TREE="$OUT_DIR/tree/$TOP"
mkdir -p "$TREE/bin" "$TREE/lib" "$TREE/share/applications" "$TREE/share/icons/hicolor/512x512/apps"
install -m 0755 "$BIN" "$TREE/bin/mateinate"
install -m 0755 "$WGPU_NATIVE_PREFIX/lib/libwgpu_native.so" "$TREE/lib/libwgpu_native.so"
install -m 0755 "$SCRIPT_DIR/mateinate" "$TREE/mateinate"
install -m 0644 "$REPO_ROOT/README.md" "$TREE/README.md"
install -m 0644 "$REPO_ROOT/LICENSE" "$TREE/LICENSE"
install -m 0644 "$SCRIPT_DIR/mateinate.desktop" "$TREE/share/applications/mateinate.desktop"
install -m 0644 "$REPO_ROOT/assets/mateinate-512.png" "$TREE/share/icons/hicolor/512x512/apps/mateinate.png"

rm -f "$TARBALL"
tar --owner=0 --group=0 --numeric-owner -czf "$TARBALL" -C "$OUT_DIR/tree" "$TOP"
say "tar.gz contents"
tar -tzvf "$TARBALL"

# ---------------------------------------------------------------------------- AppImage
APPIMAGETOOL="${APPIMAGETOOL:-$(command -v appimagetool 2>/dev/null || true)}"
if [ -z "$APPIMAGETOOL" ] || [ ! -x "$APPIMAGETOOL" ]; then
    [ "$REQUIRE_PACKAGES" = "1" ] && die "appimagetool not found (set APPIMAGETOOL)"
    echo "WARNING: appimagetool not found; skipping $TOP.AppImage" >&2
else
    say "Building AppImage with $APPIMAGETOOL"
    APPDIR="$OUT_DIR/AppDir"
    rm -rf "$APPDIR"
    install -Dm755 "$BIN" "$APPDIR/usr/bin/mateinate"
    install -Dm755 "$WGPU_NATIVE_PREFIX/lib/libwgpu_native.so" "$APPDIR/usr/lib/libwgpu_native.so"
    install -Dm755 "$SCRIPT_DIR/AppRun" "$APPDIR/AppRun"
    install -Dm644 "$SCRIPT_DIR/mateinate.desktop" "$APPDIR/mateinate.desktop"
    install -Dm644 "$SCRIPT_DIR/mateinate.desktop" "$APPDIR/usr/share/applications/mateinate.desktop"
    install -Dm644 "$REPO_ROOT/assets/mateinate-512.png" "$APPDIR/mateinate.png"
    install -Dm644 "$REPO_ROOT/assets/mateinate-512.png" "$APPDIR/usr/share/icons/hicolor/512x512/apps/mateinate.png"
    install -Dm644 "$REPO_ROOT/README.md" "$APPDIR/usr/share/doc/mateinate/README.md"
    install -Dm644 "$REPO_ROOT/LICENSE" "$APPDIR/usr/share/doc/mateinate/LICENSE"

    rm -f "$APPIMAGE"
    ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$APPIMAGETOOL" --no-appstream "$APPDIR" "$APPIMAGE"
    chmod 0755 "$APPIMAGE"

    # Validate without FUSE: the AppImage runtime extracts its squashfs payload.
    say "Validating AppImage payload (--appimage-extract)"
    rm -rf "$OUT_DIR/appimage-extract" && mkdir -p "$OUT_DIR/appimage-extract"
    (cd "$OUT_DIR/appimage-extract" && "$APPIMAGE" --appimage-extract >/dev/null)
    ROOT="$OUT_DIR/appimage-extract/squashfs-root"
    [ -x "$ROOT/AppRun" ] || die "AppImage AppRun missing or not executable"
    [ -x "$ROOT/usr/bin/mateinate" ] || die "AppImage usr/bin/mateinate missing"
    [ -f "$ROOT/usr/lib/libwgpu_native.so" ] || die "AppImage bundled libwgpu_native.so missing"
    [ -f "$ROOT/mateinate.desktop" ] || die "AppImage root .desktop missing"
    [ -f "$ROOT/mateinate.png" ] || die "AppImage root icon missing"
    (cd "$ROOT" && find . -maxdepth 4 \( -type f -o -type l \) | LC_ALL=C sort)
fi

# ---------------------------------------------------------------------------- deb (nfpm)
NFPM="${NFPM:-$(command -v nfpm 2>/dev/null || true)}"
if [ -z "$NFPM" ] || [ ! -x "$NFPM" ]; then
    [ "$REQUIRE_PACKAGES" = "1" ] && die "nfpm not found (set NFPM)"
    echo "WARNING: nfpm not found; skipping $TOP.deb" >&2
else
    say "Building .deb with $NFPM"
    NFPM_CONFIG="$OUT_DIR/nfpm.yaml"
    cat > "$NFPM_CONFIG" <<EOF
name: mateinate
arch: amd64
platform: linux
version: "$VERSION"
release: "1"
section: utils
priority: optional
maintainer: "Tobias Raabe"
description: |
  Keep your computer awake with a mate.
  Traditional mate-themed keep-awake app built with Blood and its native GPU ui package.
vendor: Tobias Raabe
homepage: https://github.com/tobiasraabe/mateinate
license: MIT
contents:
  - src: $BIN
    dst: /opt/mateinate/bin/mateinate
    file_info:
      mode: 0755
  - src: $WGPU_NATIVE_PREFIX/lib/libwgpu_native.so
    dst: /opt/mateinate/lib/libwgpu_native.so
    file_info:
      mode: 0644
  - src: $SCRIPT_DIR/mateinate
    dst: /opt/mateinate/mateinate
    file_info:
      mode: 0755
  - src: $SCRIPT_DIR/mateinate.desktop
    dst: /usr/share/applications/mateinate.desktop
    file_info:
      mode: 0644
  - src: $REPO_ROOT/assets/mateinate-512.png
    dst: /usr/share/icons/hicolor/512x512/apps/mateinate.png
    file_info:
      mode: 0644
  - src: $REPO_ROOT/README.md
    dst: /usr/share/doc/mateinate/README.md
    file_info:
      mode: 0644
  - src: $REPO_ROOT/LICENSE
    dst: /usr/share/doc/mateinate/LICENSE
    file_info:
      mode: 0644
  - src: /opt/mateinate/mateinate
    dst: /usr/bin/mateinate
    type: symlink
overrides:
  deb:
    depends:
      - libc6 (>= 2.35)
      - libgcc-s1
      - libglib2.0-0
      - libwayland-client0
      - libxcb1
      - libxcb-randr0
      - libxkbcommon0
      - libfreetype6
      - libharfbuzz0b
      - libfontconfig1
      - libvulkan1
EOF
    rm -f "$OUT_DIR"/mateinate_*.deb "$DEB"
    (cd "$OUT_DIR" && "$NFPM" pkg --config "$NFPM_CONFIG" --packager deb --target "$OUT_DIR")
    BUILT_DEB="$(find "$OUT_DIR" -maxdepth 1 -name 'mateinate_*.deb' | sed -n '1p')"
    [ -n "$BUILT_DEB" ] || die "nfpm did not produce a .deb"
    cp "$BUILT_DEB" "$DEB"

    say "dpkg-deb -I $TOP.deb"
    dpkg-deb -I "$DEB"
    say "dpkg-deb -c $TOP.deb"
    dpkg-deb -c "$DEB"
fi

# ---------------------------------------------------------------------------- summary
say "Artifacts in $DIST_DIR"
for f in "$TARBALL" "$APPIMAGE" "$DEB"; do
    if [ -f "$f" ]; then
        printf '%s  %s  (%s bytes)\n' "$(sha256sum "$f" | awk '{print $1}')" "$(basename "$f")" "$(wc -c < "$f" | tr -d ' ')"
    fi
done
