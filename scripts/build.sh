#!/bin/bash
# Builds Termino.app and Termino.saver (universal arm64 + x86_64) into ./build
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.2.1}"
OUT=build
CORE=(Sources/Core/*.swift)
TARGET_OS="macos12.0"
mkdir -p "$OUT"

icon() {
  [ -f "$OUT/icon.png" ] || swift scripts/icon.swift "$OUT/icon.png"
  if [ ! -f "$OUT/Termino.icns" ]; then
    local set="$OUT/Termino.iconset"
    rm -rf "$set"; mkdir -p "$set"
    for s in 16 32 64 128 256 512; do
      sips -z $s $s "$OUT/icon.png" --out "$set/icon_${s}x${s}.png" >/dev/null
      sips -z $((s*2)) $((s*2)) "$OUT/icon.png" --out "$set/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$set" -o "$OUT/Termino.icns"
  fi
}

plist() { # name id executable principal(optional) type
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$1</string>
  <key>CFBundleDisplayName</key><string>$1</string>
  <key>CFBundleIdentifier</key><string>$2</string>
  <key>CFBundleExecutable</key><string>$3</string>
  <key>CFBundlePackageType</key><string>$5</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleIconFile</key><string>Termino</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
  $4
</dict></plist>
EOF
}

build_app() {
  local app="$OUT/Termino.app"
  rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  for a in arm64 x86_64; do
    swiftc -Osize -wmo -swift-version 5 -target "$a-apple-$TARGET_OS" -module-name Termino \
      "${CORE[@]}" Sources/App/Updater.swift Sources/App/main.swift -framework AppKit -framework IOKit -Xlinker -dead_strip -o "$OUT/Termino-$a"
  done
  lipo -create "$OUT/Termino-arm64" "$OUT/Termino-x86_64" -output "$app/Contents/MacOS/Termino"
  cp "$OUT/Termino.icns" "$app/Contents/Resources/"
  plist "Termino" "dev.termino.app" "Termino" "<key>NSPrincipalClass</key><string>NSApplication</string>" "APPL" > "$app/Contents/Info.plist"
  strip -x "$app/Contents/MacOS/Termino"
  codesign --force --sign - "$app" >/dev/null
  echo "Built $app"
}

build_saver() {
  local sv="$OUT/Termino.saver"
  rm -rf "$sv"; mkdir -p "$sv/Contents/MacOS" "$sv/Contents/Resources"
  for a in arm64 x86_64; do
    swiftc -Osize -wmo -swift-version 5 -target "$a-apple-$TARGET_OS" -module-name TerminoSaver -parse-as-library \
      -emit-library -Xlinker -bundle "${CORE[@]}" Sources/Saver/TerminoSaverView.swift \
      -framework AppKit -framework ScreenSaver -o "$OUT/TerminoSaver-$a"
  done
  lipo -create "$OUT/TerminoSaver-arm64" "$OUT/TerminoSaver-x86_64" -output "$sv/Contents/MacOS/Termino"
  cp "$OUT/Termino.icns" "$sv/Contents/Resources/"
  cp "$OUT/icon.png" "$sv/Contents/Resources/thumbnail.png"
  plist "Termino" "dev.termino.saver" "Termino" "<key>NSPrincipalClass</key><string>TerminoSaverView</string>" "BNDL" > "$sv/Contents/Info.plist"
  strip -x "$sv/Contents/MacOS/Termino"
  codesign --force --sign - "$sv" >/dev/null
  echo "Built $sv"
}

icon
case "${1:-all}" in
  app) build_app ;;
  saver) build_saver ;;
  all) build_app; build_saver ;;
  *) echo "usage: $0 [app|saver|all]"; exit 1 ;;
esac
