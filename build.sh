#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

for arch in arm64 x86_64; do
    swift build -c release --triple "${arch}-apple-macosx14.0"
done

APP="build/ClipShelf.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

lipo -create \
    .build/arm64-apple-macosx/release/ClipShelf \
    .build/x86_64-apple-macosx/release/ClipShelf \
    -output "$APP/Contents/MacOS/ClipShelf"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

ditto -c -k --keepParent "$APP" build/ClipShelf.zip

echo "OK: $APP"
echo "ZIP: build/ClipShelf.zip"
