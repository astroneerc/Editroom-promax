#!/bin/bash
set -eu
cd "$(dirname "$0")"
python3 pack.py
for arch in amd64 arm64; do
  name="Editroom Studio.exe"
  if [ "$arch" = arm64 ]; then name='Editroom Studio ARM64.exe'; fi
  GOOS=windows GOARCH="$arch" CGO_ENABLED=0 go build -buildvcs=false -trimpath -ldflags '-s -w -H=windowsgui' -o "$name" .
  file "$name"
done
