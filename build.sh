#!/bin/bash
# ./build.sh       build build/Saibar.app for this Mac
# ./build.sh run   build and launch it
# ./build.sh dmg   build for Apple silicon and Intel, and make an installer
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:-}"
APP=build/Saibar.app
ARGS=(-c release)
if [[ "$MODE" == "dmg" ]]; then
    APP=build/dmg/Saibar.app
    rm -rf build/dmg
    ARGS+=(--arch arm64 --arch x86_64)
fi

swift build "${ARGS[@]}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build "${ARGS[@]}" --show-bin-path)/Saibar" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns Resources/MenuBarIcon*.png "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "$MODE" == "run" ]]; then
    open "$APP"
elif [[ "$MODE" == "dmg" ]]; then
    VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
    ln -sfn /Applications build/dmg/Applications
    hdiutil create -quiet -ov -volname Saibar -srcfolder build/dmg -format UDZO "build/Saibar-$VERSION.dmg"
    echo "Built build/Saibar-$VERSION.dmg"
fi
