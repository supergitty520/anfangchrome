#!/bin/sh
# Install the published macOS bundle, optionally in a custom plug-in directory.
set -eu

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

[ "$#" -le 1 ] || fail "Usage: sh install.sh [absolute-directory]"
[ "$(uname -s)" = Darwin ] || fail "AnfangChrome requires macOS."
os_version=$(sw_vers -productVersion)
[ "${os_version%%.*}" -ge 12 ] || fail "macOS 12 or newer is required."
[ "$(id -u)" -ne 0 ] || fail "Run as the Lightroom user without sudo."

version=1.0.0
digest=4f3f60627e18fc9560e43789acd0bf2fd8f0179951bd880a64b201b06f353480
asset="AnfangChrome-macOS-$version.zip"
url="https://github.com/supergitty520/anfangchrome/releases/download/v$version/$asset"
modules=${1-"$HOME/Library/Application Support/Adobe/Lightroom/Modules"}
case "$modules" in
    *.lrplugin|*.lrplugin/) fail "Choose the parent directory, not a .lrplugin bundle." ;;
    /*) ;;
    *) fail "Choose an absolute directory for the plug-in." ;;
esac
name=AnfangChrome.lrplugin
target="$modules/$name"

check_conflicts() {
    for info in "$1"/*.lrplugin/Info.lua; do
        [ -f "$info" ] || continue
        [ "$info" != "$target/Info.lua" ] || continue
        if grep -Fq 'com.suxi.filmproof' "$info"; then
            fail "Another copy uses this Lightroom ID: ${info%/Info.lua}. Resolve it in Plug-in Manager first."
        fi
    done
}

check_conflicts "$modules"
if [ "$#" -eq 0 ]; then
    check_conflicts "/Library/Application Support/Adobe/Lightroom/Modules"
fi
[ ! -L "$target" ] || fail "Found a symbolic link at $target. Check its destination first."
mkdir -p "$modules"
stage=$(mktemp -d "$modules/.anfangchrome.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM

curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --retry 2 --connect-timeout 15 --max-time 180 --output "$stage/$asset" "$url"
actual=$(shasum -a 256 < "$stage/$asset")
[ "${actual%% *}" = "$digest" ] || fail "Release checksum mismatch. Installation stopped."
unzip -q "$stage/$asset" -d "$stage"
bundle="$stage/$name"
app="$bundle/AnfangChrome Studio.app"
[ -f "$bundle/Info.lua" ] && [ -x "$bundle/film-render" ] && \
    [ -x "$app/Contents/MacOS/AnfangChromeStudio" ] || fail "Incomplete plug-in bundle."
codesign --verify --strict "$bundle/film-render"
codesign --verify --strict "$app"

if [ -e "$target" ]; then
    [ -x "$target/film-render" ] && [ -x "$target/AnfangChrome Studio.app/Contents/MacOS/AnfangChromeStudio" ] || \
        fail "An incomplete or non-executable copy exists at $target. Check it before reinstalling."
    diff -qr -x .DS_Store "$bundle" "$target" >/dev/null || \
        fail "A different copy exists at $target. Back it up and move it outside Modules before installing."
    result="Already installed"
else
    # Move on the same volume. A concurrent installation must never be overwritten.
    mv -n "$bundle" "$modules/"
    [ ! -d "$bundle" ] || fail "The destination changed during installation. Run again to verify it."
    result="Installed"
fi
printf '%s AnfangChrome %s at %s\n' "$result" "$version" "$target"
printf '%s\n' 'Open or restart Lightroom Classic and check File > Plug-in Manager for AnfangChrome.'
