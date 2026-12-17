#!/bin/zsh
# Builds Unhook.app into ./build with SwiftPM (no Xcode project needed).
#   ./build.sh            release build of build/Unhook.app
#   ./build.sh --install  also copy it to /Applications
#   ./build.sh --test     run `swift test` first
#   ./build.sh --universal  Apple silicon + Intel (for releases)
#   ./build.sh --public     leave out the toast playground and the experimental toast styles (for releases)
set -e
cd "$(dirname "$0")"

# The name is provisional: change it here (and nowhere else in the app) to rename the bundle.
APP_NAME=Unhook
BUNDLE_ID=${UNHOOK_BUNDLE_ID:-com.jordanphilips.unhook}
VERSION=${VERSION:-0.1}
BUILD_NUMBER=$(git rev-list --count HEAD 2>/dev/null || echo 1)
EXEC=Unhook        # the SwiftPM product
INSTALL=0; TEST=0; ARCH_FLAGS=(); FLAGS=(-Xswiftc -DPLAYGROUND)
for a in "$@"; do
  case $a in
    --install) INSTALL=1 ;;
    --test) TEST=1 ;;
    --universal) ARCH_FLAGS=(--arch arm64 --arch x86_64) ;;
    --public) FLAGS=() ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

(( TEST )) && swift test
swift build -c release $ARCH_FLAGS $FLAGS
BIN_DIR=$(swift build -c release $ARCH_FLAGS $FLAGS --show-bin-path)

APP="build/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$EXEC" "$APP/Contents/MacOS/$EXEC"
# UnhookCore's rules.json travels in its SwiftPM resource bundle; Bundle.module finds it in Contents/Resources.
cp -R "$BIN_DIR/Unhook_UnhookCore.bundle" "$APP/Contents/Resources/"
# the icon, compiled from design/app-icon/AppIcon.icon by design/app-icon/make.sh
cp design/app-icon/compiled/AppIcon.icns design/app-icon/compiled/Assets.car "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$EXEC</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

# Ad-hoc signature pinned to the bundle id, so macOS keeps treating rebuilds as the same app
# (login item, notification permission).
codesign --force --sign - -r="designated => identifier \"$BUNDLE_ID\"" "$APP" >/dev/null
echo "Built $APP"

if (( INSTALL )); then
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  echo "Installed /Applications/$APP_NAME.app"
fi
