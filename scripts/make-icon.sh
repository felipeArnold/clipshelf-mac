#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -r "$WORK"' EXIT

swift scripts/generate-icon.swift "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o Resources/AppIcon.icns

echo "OK: Resources/AppIcon.icns"
