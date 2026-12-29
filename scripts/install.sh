#!/bin/sh
# Mateinate one-line installer for macOS (Apple Silicon, macOS 15+) and Linux (x86_64).
#
# It is published unmodified as a release asset, so these one-liners are stable:
#
#   curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh
#   curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- --version 0.1.0
#   curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- --autostart
#   curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- --uninstall
#
# What it does:
#   - Resolves the requested version (or the latest release) from the release's SHA256SUMS.txt,
#     without using the GitHub API (no rate limits).
#   - Downloads the matching asset (macOS: Mateinate-<ver>-macos-arm64.zip; Linux:
#     Mateinate-<ver>-linux-x64.tar.gz) and verifies its SHA-256 against SHA256SUMS.txt before
#     installing anything. A missing or mismatching checksum aborts the install.
#   - Installs per-user. No sudo, no admin rights, no system directories are touched.
#       macOS: ~/Applications/Mateinate.app (or $MATEINATE_INSTALL_DIR/Mateinate.app)
#       Linux: ~/.local/opt/mateinate (or $MATEINATE_INSTALL_DIR), launcher symlink
#              ~/.local/bin/mateinate, ~/.local/share/applications/mateinate.desktop,
#              hicolor icon and an optional ~/.config/autostart/mateinate.desktop.
#   - Autostart is opt-in here (--autostart / MATEINATE_AUTOSTART=1). On macOS it writes a
#     LaunchAgent; on Linux an XDG autostart entry. Mateinate has no background/tray mode yet,
#     so it opens a visible window when you sign in.
#
# Options:
#   --version X.Y.Z | --version=vX.Y.Z   Install a specific release (env: MATEINATE_VERSION).
#   --autostart                          Enable start at sign-in (env: MATEINATE_AUTOSTART=1).
#   --no-autostart                       Disable/remove start at sign-in (env: MATEINATE_AUTOSTART=0).
#   --uninstall                          Remove the app, launcher, desktop entry, icon and autostart
#                                        entry owned by this installer.
#   -h, --help                           Show this help.
#
# Environment:
#   MATEINATE_VERSION            Same as --version.
#   MATEINATE_INSTALL_DIR        Override the install location (directory that receives
#                                Mateinate.app on macOS; the app tree on Linux).
#   MATEINATE_BIN_DIR            Linux only: where to put the `mateinate` launcher symlink
#                                (default: ~/.local/bin).
#   MATEINATE_AUTOSTART          1/true/yes/on or 0/false/no/off.
#   MATEINATE_RELEASE_BASE_URL   Override https://github.com/tobiasraabe/mateinate/releases
#                                (mirrors or local testing). SHA-256 verification always stays on.
#   XDG_DATA_HOME, XDG_CONFIG_HOME, TMPDIR, HOME  Standard overrides honoured on Linux/macOS.
#
# Note: an existing autostart entry is kept across upgrades unless --autostart/--no-autostart is
# given, so a plain re-run never silently changes that choice.
set -eu

REPO="tobiasraabe/mateinate"
RELEASE_BASE_URL="${MATEINATE_RELEASE_BASE_URL:-https://github.com/${REPO}/releases}"
VERSION="${MATEINATE_VERSION:-}"
INSTALL_DIR_OVERRIDE="${MATEINATE_INSTALL_DIR:-}"
BIN_DIR="${MATEINATE_BIN_DIR:-$HOME/.local/bin}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
ACTION="install"
AUTOSTART="keep"

die() { printf 'install.sh: error: %s\n' "$*" >&2; exit 1; }
say() { printf '==> %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

usage() {
    cat <<'EOF'
Mateinate installer for macOS (Apple Silicon, macOS 15+) and Linux (x86_64).

Usage:
  curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh
  curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- [options]
  sh install.sh [options]

Options:
  --version X.Y.Z     Install a specific release instead of the latest (env: MATEINATE_VERSION).
  --autostart         Start Mateinate at sign-in (env: MATEINATE_AUTOSTART=1).
  --no-autostart      Do not start Mateinate at sign-in / remove an existing autostart entry.
  --uninstall         Remove Mateinate and the files this installer owns for the current user.
  -h, --help          Show this help.

Environment:
  MATEINATE_VERSION            Same as --version.
  MATEINATE_INSTALL_DIR        Override the install location (directory for Mateinate.app on
                               macOS; the app tree on Linux, default ~/.local/opt/mateinate).
  MATEINATE_BIN_DIR            Linux: directory for the mateinate launcher symlink (~/.local/bin).
  MATEINATE_AUTOSTART          1/true/yes/on or 0/false/no/off.
  MATEINATE_RELEASE_BASE_URL   Override https://github.com/tobiasraabe/mateinate/releases.

Installs per-user (no sudo), verifies SHA-256 against SHA256SUMS.txt before installing, and keeps
your existing autostart choice on upgrades unless --autostart/--no-autostart is given.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --version)
            [ $# -ge 2 ] || die "--version requires a value (e.g. --version 0.1.0)"
            VERSION="$2"
            shift 2
            ;;
        --version=*)
            VERSION="${1#--version=}"
            shift
            ;;
        --autostart)
            AUTOSTART="yes"
            shift
            ;;
        --no-autostart)
            AUTOSTART="no"
            shift
            ;;
        --uninstall)
            ACTION="uninstall"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            break
            ;;
        *)
            usage >&2
            die "unknown argument: $1"
            ;;
    esac
done
[ $# -eq 0 ] || die "unexpected argument: $1"

if [ "$AUTOSTART" = "keep" ] && [ -n "${MATEINATE_AUTOSTART:-}" ]; then
    case "$(printf '%s' "$MATEINATE_AUTOSTART" | tr '[:upper:]' '[:lower:]')" in
        1|true|yes|on) AUTOSTART="yes" ;;
        0|false|no|off) AUTOSTART="no" ;;
        *) die "invalid MATEINATE_AUTOSTART value '$MATEINATE_AUTOSTART' (use 1 or 0)" ;;
    esac
fi

# ---------------------------------------------------------------------------- platform
os="$(uname -s)"
arch="$(uname -m)"
case "$os:$arch" in
    Darwin:arm64)
        PLATFORM="macos-arm64"
        ;;
    Linux:x86_64|Linux:amd64)
        PLATFORM="linux-x64"
        ;;
    Darwin:*)
        die "unsupported Mac: macOS on '$arch' is not supported (macOS 15+ on Apple Silicon / arm64 only)"
        ;;
    Linux:*)
        die "unsupported Linux architecture '$arch' (x86_64 only)"
        ;;
    *)
        die "unsupported platform: $os $arch (supported: macOS arm64, Linux x86_64)"
        ;;
esac

# ---------------------------------------------------------------------------- helpers
sha256_file() {
    if have sha256sum; then
        sha256sum "$1" | awk '{print $1}'
    elif have shasum; then
        shasum -a 256 "$1" | awk '{print $1}'
    elif have openssl; then
        openssl dgst -sha256 "$1" | awk '{print $NF}'
    else
        die "need sha256sum, shasum, or openssl to verify downloads"
    fi
}

checksum_for() {
    # checksum_for <SHA256SUMS.txt> <asset-name>: prints the single lowercase SHA-256 for an exact
    # asset name; exits non-zero on missing, malformed or conflicting entries (fail-closed).
    LC_ALL=C awk -v want="$2" '
        { line = $0; sub(/\r$/, "", line) }
        line ~ /^[[:space:]]*$/ || line ~ /^#/ { next }
        {
            if (NF != 2) next
            digest = $1
            name = $2
            sub(/^\*/, "", name)
            if (length(digest) != 64 || digest !~ /^[0-9a-fA-F]+$/) next
            if (name != want) next
            d = tolower(digest)
            if (found != "" && found != d) { conflict = 1; exit }
            found = d
        }
        END {
            if (conflict) exit 3
            if (found == "") exit 1
            print found
        }
    ' "$1"
}

version_from_checksums() {
    # Reads the newest Mateinate X.Y.Z version mentioned by versioned assets in SHA256SUMS.txt.
    v="$(LC_ALL=C sed -n 's/^[0-9a-fA-F]\{64\} [ *]Mateinate-\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)-.*$/\1/p' "$1" | tr -d '\r' | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1)"
    [ -n "$v" ] || die "could not determine the latest version from SHA256SUMS.txt"
    printf '%s\n' "$v"
}

normalize_version() {
    v="$1"
    case "$v" in
        v*|V*) v="${v#?}" ;;
    esac
    printf '%s' "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "invalid version '$1' (expected X.Y.Z, e.g. 0.1.0)"
    printf '%s\n' "$v"
}

download() {
    curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$2" "$1" || die "download failed: $1"
}

xml_escape() {
    printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# ---------------------------------------------------------------------------- uninstall
# An override or stale state file must never authorize removal of unrelated data.
check_linux_target() {
    case "$install_dir" in
        /|*/|*/.|*/..|"$HOME") die "unsafe install directory: $install_dir" ;;
        /*) ;;
        *) die "use an absolute install directory" ;;
    esac
    [ ! -L "$install_dir" ] || die "refusing a symlink as the install directory"
    if [ -e "$install_dir" ]; then
        [ -f "$install_dir/.mateinate-install" ] &&
            [ -f "$install_dir/bin/mateinate" ] ||
            die "refusing to replace or remove an unmanaged directory: $install_dir"
    fi
}

uninstall_linux() {
    install_dir="$INSTALL_DIR_OVERRIDE"
    state_file="$DATA_HOME/mateinate/install-dir"
    if [ -z "$install_dir" ] && [ -f "$state_file" ]; then
        install_dir="$(sed -n '1p' "$state_file")"
    fi
    [ -n "$install_dir" ] || install_dir="$HOME/.local/opt/mateinate"
    check_linux_target


    removed=0
    if [ -d "$install_dir" ]; then rm -rf "$install_dir"; echo "Removed $install_dir"; removed=1; fi
    if [ -L "$BIN_DIR/mateinate" ] && [ "$(readlink "$BIN_DIR/mateinate")" = "$install_dir/mateinate" ]; then
        rm -f "$BIN_DIR/mateinate"
        echo "Removed $BIN_DIR/mateinate"
        removed=1
    fi
    if [ -f "$DATA_HOME/applications/mateinate.desktop" ]; then
        rm -f "$DATA_HOME/applications/mateinate.desktop"
        echo "Removed $DATA_HOME/applications/mateinate.desktop"
        removed=1
    fi
    if [ -f "$DATA_HOME/icons/hicolor/512x512/apps/mateinate.png" ]; then
        rm -f "$DATA_HOME/icons/hicolor/512x512/apps/mateinate.png"
        echo "Removed $DATA_HOME/icons/hicolor/512x512/apps/mateinate.png"
        removed=1
    fi
    if [ -f "$CONFIG_HOME/autostart/mateinate.desktop" ]; then
        rm -f "$CONFIG_HOME/autostart/mateinate.desktop"
        echo "Removed $CONFIG_HOME/autostart/mateinate.desktop"
        removed=1
    fi
    if [ -f "$state_file" ]; then
        rm -f "$state_file"
        removed=1
    fi
    rmdir "$DATA_HOME/mateinate" 2>/dev/null || true
    rmdir "$DATA_HOME/icons/hicolor/512x512/apps" "$DATA_HOME/icons/hicolor/512x512" 2>/dev/null || true

    if have update-desktop-database; then update-desktop-database "$DATA_HOME/applications" >/dev/null 2>&1 || true; fi

    if [ "$removed" -eq 0 ]; then
        echo "Mateinate is not installed for this user (nothing to remove)."
    else
        echo "Mateinate was uninstalled."
    fi
}

uninstall_macos() {
    app_dir="${INSTALL_DIR_OVERRIDE:-$HOME/Applications}"
    app="$app_dir/Mateinate.app"
    if [ -e "$app" ] || [ -L "$app" ]; then
        [ ! -L "$app" ] && [ -f "$app/Contents/MacOS/mateinate" ] ||
            die "refusing to replace or remove an unrelated app: $app"
    fi
    plist="$HOME/Library/LaunchAgents/io.github.tobiasraabe.mateinate.plist"

    if have launchctl; then
        launchctl bootout "gui/$(id -u)/io.github.tobiasraabe.mateinate" >/dev/null 2>&1 || true
    fi

    removed=0
    if [ -f "$plist" ]; then rm -f "$plist"; echo "Removed $plist"; removed=1; fi
    if [ -d "$app" ]; then rm -rf "$app"; echo "Removed $app"; removed=1; fi

    if [ "$removed" -eq 0 ]; then
        echo "Mateinate is not installed at $app (nothing to remove)."
    else
        echo "Mateinate was uninstalled."
    fi
}

if [ "$ACTION" = "uninstall" ]; then
    if [ "$PLATFORM" = "macos-arm64" ]; then uninstall_macos; else uninstall_linux; fi
    exit 0
fi

# ---------------------------------------------------------------------------- download + verify
have curl || die "curl is required (install curl and re-run)"
base="$(printf '%s' "$RELEASE_BASE_URL" | sed 's:/*$::')"
case "$base" in
    https://*|http://*) ;;
    *) die "MATEINATE_RELEASE_BASE_URL must start with https:// (or http:// for local testing): '$base'" ;;
esac

TMP="$(mktemp -d "${TMPDIR:-/tmp}/mateinate-install.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

if [ -n "$VERSION" ] && [ "$VERSION" != "latest" ]; then
    VERSION="$(normalize_version "$VERSION")"
    SUMS_URL="$base/download/v$VERSION/SHA256SUMS.txt"
else
    VERSION=""
    SUMS_URL="$base/latest/download/SHA256SUMS.txt"
fi

say "Fetching checksums: $SUMS_URL"
download "$SUMS_URL" "$TMP/SHA256SUMS.txt"

if [ -z "$VERSION" ]; then
    VERSION="$(version_from_checksums "$TMP/SHA256SUMS.txt")"
    say "Latest version: $VERSION"
fi

case "$PLATFORM" in
    macos-arm64) ASSET="Mateinate-$VERSION-macos-arm64.zip" ;;
    linux-x64)   ASSET="Mateinate-$VERSION-linux-x64.tar.gz" ;;
esac

EXPECTED="$(checksum_for "$TMP/SHA256SUMS.txt" "$ASSET")" || die "SHA256SUMS.txt has no valid entry for $ASSET"
[ "${#EXPECTED}" -eq 64 ] || die "unexpected checksum length for $ASSET"

ASSET_URL="$base/download/v$VERSION/$ASSET"
say "Downloading $ASSET"
download "$ASSET_URL" "$TMP/$ASSET"

ACTUAL="$(sha256_file "$TMP/$ASSET" | tr 'A-F' 'a-f')"
if [ "$ACTUAL" != "$EXPECTED" ]; then
    die "SHA-256 mismatch for $ASSET (expected $EXPECTED, got $ACTUAL); refusing to install"
fi
say "Verified SHA-256: $ACTUAL"

# ---------------------------------------------------------------------------- macOS install
write_launch_agent() {
    plist="$1"
    program="$2"
    program_xml="$(xml_escape "$program")"
    mkdir -p "$(dirname "$plist")"
    cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>io.github.tobiasraabe.mateinate</string>
	<key>ProgramArguments</key>
	<array>
		<string>${program_xml}</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
</dict>
</plist>
EOF
}

install_macos() {
    app_dir="${INSTALL_DIR_OVERRIDE:-$HOME/Applications}"
    app="$app_dir/Mateinate.app"
    if [ -e "$app" ] || [ -L "$app" ]; then
        [ ! -L "$app" ] && [ -f "$app/Contents/MacOS/mateinate" ] ||
            die "refusing to replace or remove an unrelated app: $app"
    fi
    plist="$HOME/Library/LaunchAgents/io.github.tobiasraabe.mateinate.plist"

    have ditto || die "ditto is required on macOS"
    mkdir -p "$TMP/unpack"
    ditto -x -k "$TMP/$ASSET" "$TMP/unpack"
    src="$TMP/unpack/Mateinate.app"
    [ -d "$src" ] || die "archive does not contain Mateinate.app"
    [ -x "$src/Contents/MacOS/mateinate" ] || die "Mateinate.app is missing Contents/MacOS/mateinate"

    mkdir -p "$app_dir"
    stage="$(mktemp -d "$app_dir/.mateinate.XXXXXX")"
    ditto "$src" "$stage/new"
    if [ -e "$app" ]; then mv "$app" "$stage/old"; fi
    if ! mv "$stage/new" "$app"; then
        if [ -d "$stage/old" ]; then mv "$stage/old" "$app"; fi
        die "could not install $app"
    fi
    rm -rf "$stage"


    case "$AUTOSTART" in
        yes)
            write_launch_agent "$plist" "$app/Contents/MacOS/mateinate"
            if have plutil; then plutil -lint "$plist" >/dev/null || die "generated LaunchAgent plist is invalid"; fi
            say "Autostart enabled: $plist (starts at next login with a visible window; no tray mode yet)"
            ;;
        no)
            if have launchctl; then launchctl bootout "gui/$(id -u)/io.github.tobiasraabe.mateinate" >/dev/null 2>&1 || true; fi
            if [ -f "$plist" ]; then rm -f "$plist"; say "Autostart disabled."; fi
            ;;
        keep)
            if [ -f "$plist" ]; then
                say "Autostart left enabled ($plist)"
            else
                say "Autostart: off (pass --autostart to start Mateinate at login)"
            fi
            ;;
    esac

    printf '\n'
    printf 'Mateinate %s installed to %s\n' "$VERSION" "$app"
    printf 'Run it with: open "%s"\n' "$app"
    printf 'If Mateinate is already running, quit it and reopen it to use the new version.\n'
    printf 'This build is ad-hoc signed and not notarized; see the README if Gatekeeper still warns.\n'
    printf 'Uninstall with: sh install.sh --uninstall\n'
}

# ---------------------------------------------------------------------------- Linux install
write_desktop_entry() {
    path="$1"
    exec_path="$2"
    extra="$3"
    {
        printf '%s\n' '[Desktop Entry]'
        printf '%s\n' 'Type=Application'
        printf '%s\n' 'Name=Mateinate'
        printf '%s\n' 'Comment=Keep your computer awake with a mate'
        printf 'Exec="%s"\n' "$exec_path"
        printf '%s\n' 'Icon=mateinate'
        printf '%s\n' 'Terminal=false'
        printf '%s\n' 'Categories=Utility;'
        printf '%s\n' 'StartupNotify=true'
        printf '%s\n' 'Keywords=awake;caffeine;keep awake;sleep;inhibit;'
        if [ -n "$extra" ]; then printf '%s\n' "$extra"; fi
    } > "$path"
}

install_linux() {
    install_dir="${INSTALL_DIR_OVERRIDE:-$HOME/.local/opt/mateinate}"
    state_dir="$DATA_HOME/mateinate"
    state_file="$state_dir/install-dir"
    top="Mateinate-$VERSION-linux-x64"
    autostart_file="$CONFIG_HOME/autostart/mateinate.desktop"
    app_desktop="$DATA_HOME/applications/mateinate.desktop"
    icon_target="$DATA_HOME/icons/hicolor/512x512/apps/mateinate.png"

    mkdir -p "$TMP/unpack"
    tar -xzf "$TMP/$ASSET" -C "$TMP/unpack"
    src="$TMP/unpack/$top"
    [ -d "$src" ] || die "archive does not contain $top/"
    [ -x "$src/bin/mateinate" ] || die "archive is missing bin/mateinate"
    [ -f "$src/lib/libwgpu_native.so" ] || die "archive is missing lib/libwgpu_native.so"
    [ -f "$src/mateinate" ] || die "archive is missing the mateinate launcher"

    check_linux_target
    if [ -e "$BIN_DIR/mateinate" ] || [ -L "$BIN_DIR/mateinate" ]; then
        [ -L "$BIN_DIR/mateinate" ] && [ "$(readlink "$BIN_DIR/mateinate")" = "$install_dir/mateinate" ] ||
            die "refusing to overwrite an unrelated launcher: $BIN_DIR/mateinate"
    fi
    parent="$(dirname "$install_dir")"
    mkdir -p "$parent"
    stage="$(mktemp -d "$parent/.mateinate.XXXXXX")"
    cp -R "$src" "$stage/new"
    chmod 0755 "$stage/new/mateinate" "$stage/new/bin/mateinate"
    touch "$stage/new/.mateinate-install"
    if [ -e "$install_dir" ]; then mv "$install_dir" "$stage/old"; fi
    if ! mv "$stage/new" "$install_dir"; then
        if [ -d "$stage/old" ]; then mv "$stage/old" "$install_dir"; fi
        die "could not install $install_dir"
    fi
    rm -rf "$stage"

    mkdir -p "$BIN_DIR"
    ln -sfn "$install_dir/mateinate" "$BIN_DIR/mateinate"

    mkdir -p "$DATA_HOME/applications" "$DATA_HOME/icons/hicolor/512x512/apps"
    exec_path="$(printf '%s' "$BIN_DIR/mateinate" | sed 's/%/%%/g')"
    write_desktop_entry "$app_desktop" "$exec_path" ''
    cp "$install_dir/share/icons/hicolor/512x512/apps/mateinate.png" "$icon_target"

    if have update-desktop-database; then update-desktop-database "$DATA_HOME/applications" >/dev/null 2>&1 || true; fi
    if have gtk-update-icon-cache; then gtk-update-icon-cache -q -t "$DATA_HOME/icons/hicolor" >/dev/null 2>&1 || true; fi

    mkdir -p "$state_dir"
    printf '%s\n' "$install_dir" > "$state_file"

    case "$AUTOSTART" in
        yes)
            mkdir -p "$CONFIG_HOME/autostart"
            write_desktop_entry "$autostart_file" "$exec_path" 'X-GNOME-Autostart-enabled=true'
            say "Autostart enabled: $autostart_file (opens a visible window at login; no tray mode yet)"
            ;;
        no)
            if [ -f "$autostart_file" ]; then rm -f "$autostart_file"; say "Autostart disabled."; fi
            ;;
        keep)
            if [ -f "$autostart_file" ]; then
                say "Autostart left enabled ($autostart_file)"
            else
                say "Autostart: off (pass --autostart to start Mateinate at login)"
            fi
            ;;
    esac

    printf '\n'
    printf 'Mateinate %s installed to %s\n' "$VERSION" "$install_dir"
    printf 'Launcher: %s -> %s\n' "$BIN_DIR/mateinate" "$install_dir/mateinate"
    case ":${PATH:-}:" in
        *":$BIN_DIR:"*)
            printf 'Run it with: mateinate\n'
            ;;
        *)
            printf 'Run it with: %s/mateinate\n' "$BIN_DIR"
            printf 'Note: %s is not on your PATH. Add it with:\n' "$BIN_DIR"
            printf '  export PATH="%s:$PATH"\n' "$BIN_DIR"
            ;;
    esac
    printf 'A desktop launcher (Mateinate) was installed in %s.\n' "$DATA_HOME/applications"
    printf 'If Mateinate is already running, quit it and reopen it to use the new version.\n'
    printf 'Uninstall with: sh install.sh --uninstall\n'
}

case "$PLATFORM" in
    macos-arm64) install_macos ;;
    linux-x64)   install_linux ;;
esac
