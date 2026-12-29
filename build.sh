#!/bin/bash
# Build locally without a signing team or package downloads.
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if [[ "$(uname -m)" != arm64 ]]; then
    echo "Use a native arm64 shell on an Apple silicon Mac." >&2
    exit 1
fi
config="${CONFIGURATION:-Release}"
case "$config" in
    Debug|Release) ;;
    *) echo "Use CONFIGURATION=Debug or CONFIGURATION=Release." >&2; exit 2 ;;
esac
xcrun xcodebuild -project EditroomStudio.xcodeproj -scheme EditroomStudio \
    -configuration "$config" -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$PWD/build" -jobs "${JOBS:-4}" -quiet build
app="$PWD/build/Build/Products/$config/Editroom Studio.app"
codesign --verify --deep --strict "$app"
for resource in Base.mp4 LICENSE NOTICE.txt pyJianYingDraft-LICENSE.txt; do
    test -s "$app/Contents/Resources/$resource"
done
echo "$app"
