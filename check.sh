#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export CONFIGURATION="${CONFIGURATION:-Debug}"
./build.sh
"build/Build/Products/$CONFIGURATION/Editroom Studio.app/Contents/MacOS/EditroomStudio" \
    --studio-test "$PWD/Tests/timeline.json"
