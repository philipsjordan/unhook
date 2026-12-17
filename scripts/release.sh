#!/bin/zsh
# Builds a universal (Apple silicon + Intel) Unhook for GitHub Releases:
#   dist/Unhook-<version>.zip   for Homebrew
#   dist/Unhook-<version>.dmg   for people who download it by hand
# Signed ad hoc for now (no Developer ID yet), so macOS asks once before the first open.
#   scripts/release.sh 0.1.0
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=${1:?usage: scripts/release.sh <version>}
APP=build/Unhook.app
OUT=dist

VERSION=$VERSION ./build.sh --test --universal --public

archs=$(lipo -archs "$APP/Contents/MacOS/Unhook")
[[ "$archs" == *x86_64* && "$archs" == *arm64* ]] || { echo "Not universal: $archs"; exit 1; }
xattr -cr "$APP" # no Finder or download attributes in the zip (they'd show up as ._ files)
codesign --verify --deep --strict "$APP"

rm -rf "$OUT" && mkdir -p "$OUT"
ditto -c -k --norsrc --noextattr --noacl --keepParent "$APP" "$OUT/Unhook-$VERSION.zip"

STAGE=$(mktemp -d)
ditto --norsrc --noextattr --noacl "$APP" "$STAGE/Unhook.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "Unhook $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$OUT/Unhook-$VERSION.dmg"
rm -rf "$STAGE"

echo
ls -lh "$OUT"
(cd "$OUT" && shasum -a 256 *)
