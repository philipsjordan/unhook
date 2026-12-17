#!/bin/bash
# Installs or updates Unhook from the latest GitHub release.
#
#   curl -fsSL https://raw.githubusercontent.com/philipsjordan/unhook/main/install.sh | bash
#
# Puts Unhook.app where it already is, else in /Applications (or ~/Applications when that isn't writable), then opens
# it: it lives in the menu bar. If Unhook is running, it's quit first and opened again after (it keeps no unsaved
# state). Set UNHOOK_DIR to choose the folder.
# Uninstall: the same command with `-s -- --uninstall` after `bash`.
set -euo pipefail

REPO="philipsjordan/unhook"
APP="Unhook.app"

say() { printf '%s\n' "$*"; }
fail() { printf 'unhook: %s\n' "$*" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || fail "Unhook is a macOS app."
major=$(sw_vers -productVersion | cut -d. -f1)
(( major >= 14 )) || fail "Unhook needs macOS 14 Sonoma or later."

# Where it goes: an existing install wins, so updates replace it in place
if [[ -n "${UNHOOK_DIR:-}" ]]; then
  dir="$UNHOOK_DIR"
elif [[ -d "/Applications/$APP" ]]; then
  dir="/Applications"
elif [[ -d "$HOME/Applications/$APP" ]]; then
  dir="$HOME/Applications"
elif [[ -w "/Applications" ]]; then
  dir="/Applications"
else
  dir="$HOME/Applications"
fi

# Quit a running Unhook (by its path, so another app named Unhook is left alone) and wait for it to go
quit_running() {
  pkill -f "$dir/$APP/Contents/MacOS/" 2>/dev/null || return 0
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -f "$dir/$APP/Contents/MacOS/" >/dev/null || return 0
    sleep 0.3
  done
}

if [[ "${1:-}" == "--uninstall" ]]; then
  quit_running
  rm -rf "$dir/$APP"
  say "Removed $dir/$APP. Settings stay in ~/Library/Preferences (defaults delete com.jordanphilips.unhook removes them too)."
  exit 0
fi

say "Finding the latest release…"
url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*\.zip"' | head -1 | cut -d'"' -f4)
[[ -n "$url" ]] || fail "couldn't find a release to download."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
say "Downloading $(basename "$url")…"
curl -fL --progress-bar -o "$tmp/unhook.zip" "$url"
ditto -x -k "$tmp/unhook.zip" "$tmp"
[[ -d "$tmp/$APP" ]] || fail "the download doesn't contain $APP."

quit_running
mkdir -p "$dir"
rm -rf "${dir:?}/$APP"
ditto "$tmp/$APP" "$dir/$APP"
# Not notarised yet: without this, macOS would ask before the first open
xattr -dr com.apple.quarantine "$dir/$APP" 2>/dev/null || true

version=$(defaults read "$dir/$APP/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "")
say "Installed Unhook $version in $dir."
if [[ -z "${UNHOOK_NO_OPEN:-}" ]]; then
  open "$dir/$APP"
  say "Unhook is in your menu bar. Copy a link and it's cleaned."
else
  say "Open Unhook: it lives in your menu bar. Copy a link and it's cleaned."
fi
