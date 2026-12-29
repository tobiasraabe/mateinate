#!/bin/sh
# Exercise the real tarball without installing into the runner's user profile.
set -eu
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
export HOME="$root/home" XDG_DATA_HOME="$root/data" XDG_CONFIG_HOME="$root/config"
export MATEINATE_INSTALL_DIR="$HOME/app" MATEINATE_BIN_DIR="$HOME/bin"
export ARTIFACTS="$PWD/dist"
mkdir -p "$HOME" "$root/tools"
(cd "$ARTIFACTS" && sha256sum Mateinate-*-linux-x64.tar.gz) > "$root/SHA256SUMS.txt"
export FIXTURE="$root"
cat > "$root/tools/curl" <<'EOF'
#!/bin/sh
set -eu
while [ "$1" != -o ]; do shift; done
case "$3" in
    */SHA256SUMS.txt) cp "$FIXTURE/SHA256SUMS.txt" "$2" ;;
    *) cp "$ARTIFACTS/${3##*/}" "$2" ;;
esac
EOF
chmod +x "$root/tools/curl"
export PATH="$root/tools:$PATH"

mkdir "$HOME/other"
touch "$HOME/other/keep"
for action in --autostart --uninstall; do
    if MATEINATE_INSTALL_DIR="$HOME/other" sh scripts/install.sh "$action"; then
        echo "Unexpected success for an unrelated directory" >&2
        exit 1
    fi
    test -f "$HOME/other/keep"
done
sh scripts/install.sh --autostart
test -x "$HOME/bin/mateinate"
test -f "$XDG_CONFIG_HOME/autostart/mateinate.desktop"
sh scripts/install.sh --no-autostart
test ! -e "$XDG_CONFIG_HOME/autostart/mateinate.desktop"
test -x "$HOME/bin/mateinate"
sh scripts/install.sh --uninstall
test ! -e "$HOME/app"
test ! -L "$HOME/bin/mateinate"
