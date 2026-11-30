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
SIGN_IDENTITY="${CODESIGN_IDENTITY:-ClipShelf}"
if security find-identity -p codesigning | grep -q "\"$SIGN_IDENTITY\""; then
    codesign --force --sign "$SIGN_IDENTITY" "$APP"
else
    echo "AVISO: certificado '$SIGN_IDENTITY' não encontrado, assinando ad-hoc (a permissão de Acessibilidade será perdida a cada build)"
    codesign --force --sign - "$APP"
fi

ditto -c -k --keepParent "$APP" build/ClipShelf.zip

echo "OK: $APP"
echo "ZIP: build/ClipShelf.zip"
