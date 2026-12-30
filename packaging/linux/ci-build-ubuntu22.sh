#!/usr/bin/env bash
# Builds and packages Mateinate for Linux x64 inside an Ubuntu 22.04 (glibc 2.35) environment,
# which is the compatibility baseline for the release artifacts. Runs as root in the official
# ubuntu:22.04 image; from the repository root on any host with Docker:
#
#   docker run --rm -e VERSION=0.1.0 -v "$PWD:/workspace" -w /workspace \
#     ubuntu:22.04 bash packaging/linux/ci-build-ubuntu22.sh
#
# Installs: Clang/LLD 19 (apt.llvm.org jammy), the real pkg/ui desktop dev libraries,
# wgpu-native v29.0.0.0 into /usr/local (SHA-256 verified), Blood 0.0.26 (official installer,
# SHA-256 verified by that installer), appimagetool 1.9.1 (SHA-256 verified) and nfpm 2.49.2
# (SHA-256 verified). All tool downloads are pinned; bump the versions and checksums together.
set -euo pipefail

APP_VERSION="${VERSION:?set VERSION to the Mateinate version, e.g. 0.1.0}"
# Note: /etc/os-release below sets VERSION to the distro version, so keep APP_VERSION separately.
export DEBIAN_FRONTEND=noninteractive

BLOOD_VERSION="0.0.26"
WGPU_NATIVE_VERSION="v29.0.0.0"
WGPU_ZIP_SHA256="cf614af80f23c6364a13f6569e7ae4ca7367ebf6062e3d3d6e80e205264636b4"
APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"
NFPM_VERSION="2.49.2"
NFPM_SHA256="494554fc9105c0bcea5c5e8e6cb9b4ac155ff5b22f27501c9e9e8d8803ca1c15"
LLVM_MAJOR="19"

say() { echo "==> $*"; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$REPO_ROOT"

say "Build environment"
# shellcheck disable=SC1091
. /etc/os-release
echo "PRETTY_NAME=$PRETTY_NAME"
uname -sm
ldd --version | sed -n '1p'

# ---------------------------------------------------------------------------- toolchain
say "Installing base tools (the ubuntu:22.04 image has no curl yet)"
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    ca-certificates curl git unzip xz-utils file binutils

say "Installing Clang/LLD ${LLVM_MAJOR} and pkg/ui desktop development libraries"
install -d -m 0755 /etc/apt/keyrings
curl -fsSL --retry 3 https://apt.llvm.org/llvm-snapshot.gpg.key -o /etc/apt/keyrings/llvm.asc
echo "deb [signed-by=/etc/apt/keyrings/llvm.asc] http://apt.llvm.org/jammy/ llvm-toolchain-jammy-${LLVM_MAJOR} main" > /etc/apt/sources.list.d/llvm.list
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    "clang-${LLVM_MAJOR}" "lld-${LLVM_MAJOR}" "libclang-rt-${LLVM_MAJOR}-dev" \
    libwayland-dev libxkbcommon-dev libxcb1-dev libxcb-randr0-dev \
    libfreetype-dev libharfbuzz-dev libfontconfig1-dev libdbus-1-dev libglib2.0-dev dbus-daemon python3-dbus python3-gi pkg-config

ln -sf "$(command -v "clang-${LLVM_MAJOR}")" /usr/local/bin/clang
if command -v "ld.lld-${LLVM_MAJOR}" >/dev/null 2>&1; then
    ln -sf "$(command -v "ld.lld-${LLVM_MAJOR}")" /usr/local/bin/ld.lld
else
    ln -sf "/usr/lib/llvm-${LLVM_MAJOR}/bin/ld.lld" /usr/local/bin/ld.lld
fi
if command -v "lld-${LLVM_MAJOR}" >/dev/null 2>&1; then
    ln -sf "$(command -v "lld-${LLVM_MAJOR}")" /usr/local/bin/lld
fi
clang --version | sed -n '1p'
ld.lld --version | sed -n '1p'

# ---------------------------------------------------------------------------- wgpu-native
# Blood's native link only allows -I/-L under the package root, /usr/lib, /usr/local/lib or
# /opt/homebrew/lib, so install wgpu-native's headers and shared library into /usr/local (the
# location the pkg/ui README documents). The packaged artifacts still bundle their own copy of
# libwgpu_native.so and resolve it from lib/ (RUNPATH + launcher LD_LIBRARY_PATH), so end users
# never need /usr/local/lib/libwgpu_native.so.
say "Installing wgpu-native ${WGPU_NATIVE_VERSION} into /usr/local (headers + libwgpu_native.so)"
WGPU_UNPACK="/tmp/wgpu-native"
rm -rf "$WGPU_UNPACK"
mkdir -p "$WGPU_UNPACK"
curl -fsSL --retry 3 -o /tmp/wgpu-native.zip \
    "https://github.com/gfx-rs/wgpu-native/releases/download/${WGPU_NATIVE_VERSION}/wgpu-linux-x86_64-release.zip"
echo "${WGPU_ZIP_SHA256}  /tmp/wgpu-native.zip" | sha256sum -c -
unzip -q -o /tmp/wgpu-native.zip -d "$WGPU_UNPACK"
rm -rf /usr/local/include/webgpu
install -d -m 0755 /usr/local/include/webgpu /usr/local/lib
install -m 0644 "$WGPU_UNPACK/include/webgpu/webgpu.h" "$WGPU_UNPACK/include/webgpu/wgpu.h" /usr/local/include/webgpu/
install -m 0755 "$WGPU_UNPACK/lib/libwgpu_native.so" /usr/local/lib/libwgpu_native.so
test -f /usr/local/include/webgpu/webgpu.h
test -f /usr/local/include/webgpu/wgpu.h
test -f /usr/local/lib/libwgpu_native.so
export WGPU_NATIVE_PREFIX="/usr/local"

# ---------------------------------------------------------------------------- Blood
say "Installing Blood ${BLOOD_VERSION} (pinned to package.blood toolchain)"
curl -fsSL --retry 3 -o /tmp/blood-install.sh \
    "https://raw.githubusercontent.com/anomalyco/blood/v${BLOOD_VERSION}/tools/install/install.sh"
sh /tmp/blood-install.sh --root /root/.blood --version "${BLOOD_VERSION}" --repo anomalyco/blood
export PATH="/root/.blood/bin:$PATH"
blood --version

# ---------------------------------------------------------------------------- packaging tools
say "Installing appimagetool ${APPIMAGETOOL_VERSION} and nfpm ${NFPM_VERSION}"
mkdir -p /opt/tools
curl -fsSL --retry 3 -o /opt/tools/appimagetool \
    "https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_VERSION}/appimagetool-x86_64.AppImage"
echo "${APPIMAGETOOL_SHA256}  /opt/tools/appimagetool" | sha256sum -c -
chmod 0755 /opt/tools/appimagetool
curl -fsSL --retry 3 -o /tmp/nfpm.tar.gz \
    "https://github.com/goreleaser/nfpm/releases/download/v${NFPM_VERSION}/nfpm_${NFPM_VERSION}_Linux_x86_64.tar.gz"
echo "${NFPM_SHA256}  /tmp/nfpm.tar.gz" | sha256sum -c -
tar -xzf /tmp/nfpm.tar.gz -C /usr/local/bin nfpm
chmod 0755 /usr/local/bin/nfpm
/usr/local/bin/nfpm --version

# ---------------------------------------------------------------------------- check, test, package
export BLOOD_CC="$REPO_ROOT/packaging/linux/wgpu-clang"
export APPIMAGETOOL="/opt/tools/appimagetool"
export NFPM="/usr/local/bin/nfpm"
export REQUIRE_PACKAGES=1

say "Test tray registration, activation, host loss and quit in an isolated session"
clang -I. packaging/linux/tray_test.c $(pkg-config --cflags --libs gio-2.0) -o /tmp/tray-test
timeout 20 dbus-run-session -- /usr/bin/python3 packaging/linux/tray_test.py /tmp/tray-test

say "blood check"
blood check
say "blood test"
blood test
say "blood lint"
blood lint
say "Packaging Linux x64 artifacts (Mateinate version ${APP_VERSION})"
bash packaging/linux/package.sh "${APP_VERSION}"
