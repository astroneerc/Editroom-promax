#!/bin/bash
# Bundle an ad hoc signed Apple silicon build without local debug paths.
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
CONFIGURATION=Release ./check.sh
app="build/Build/Products/Release/Editroom Studio.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
mkdir -p dist
stage=$(mktemp -d "$PWD/build/publish.XXXXXX")
bundle="$stage/Editroom Studio.app"
ditto --noextattr --noqtn "$app" "$bundle"
exe="$bundle/Contents/MacOS/EditroomStudio"
xcrun strip -S -x "$exe"
codesign --force --sign - --options runtime --timestamp=none "$bundle"
codesign --verify --deep --strict "$bundle"
if LC_ALL=C grep -a -q '/Users/' "$exe"; then
    echo "Refusing to package a build with local paths." >&2
    exit 1
fi
"$exe" --studio-test "$PWD/Tests/timeline.json"
target="$PWD/dist/Editroom-Studio-macOS-$version-arm64.zip"
ditto -c -k --norsrc --keepParent "$bundle" "$target"
unzip -tq "$target"
echo "$target"
