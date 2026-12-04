#!/usr/bin/env bash
# Builds an ad-hoc signed "Cihaz Kontrol.app" into ./dist.
#
#   scripts/build-app.sh          # test, build, bundle
#   scripts/build-app.sh --open   # also launch it
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/Cihaz Kontrol.app"
cd "$ROOT"

# XCTest ships only with Xcode; Command Line Tools can build the app but not run the tests.
if xcrun --find xctest >/dev/null 2>&1; then
  echo "▸ Testler…"
  swift test --quiet
else
  echo "▸ Testler atlandı (Xcode gerekir)."
fi

echo "▸ Derleniyor (release)…"
swift build -c release --quiet
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "▸ Paket oluşturuluyor…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/CihazKontrol" "$APP/Contents/MacOS/CihazKontrol"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --sign - "$APP"

echo "✓ $APP"
if [[ "${1:-}" == "--open" ]]; then open "$APP"; fi
