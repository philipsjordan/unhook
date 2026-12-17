#!/bin/zsh
# Compiles AppIcon.icon (Icon Composer) into Assets.car + AppIcon.icns, which build.sh copies into the app.
# Needs full Xcode (actool); the outputs are committed so ./build.sh doesn't.
set -e
cd "$(dirname "$0")"
OUT=compiled
rm -rf $OUT && mkdir -p $OUT
xcrun actool AppIcon.icon --compile $OUT --platform macosx --minimum-deployment-target 14.0 \
  --app-icon AppIcon --output-partial-info-plist $OUT/partial.plist >/dev/null
rm $OUT/partial.plist
ls $OUT
