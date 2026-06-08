#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="HyperPilot"
BUNDLE="$ROOT/dist/$APP_NAME.app"
BINARY="$ROOT/.build/release/$APP_NAME"
MODE="${1:-}"

cd "$ROOT"

if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  pkill -x "$APP_NAME" || true
  sleep 0.5
fi

swift build -c release

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BINARY" "$BUNDLE/Contents/MacOS/$APP_NAME"
cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>HyperPilot</string>
  <key>CFBundleIdentifier</key>
  <string>club.luolaoshi.hyperpilot</string>
  <key>CFBundleName</key>
  <string>HyperPilot</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

/usr/bin/codesign --force --deep --sign - --identifier club.luolaoshi.hyperpilot --requirements '=designated => identifier "club.luolaoshi.hyperpilot"' "$BUNDLE" >/dev/null

case "$MODE" in
  --smoke-test)
    "$BINARY" --smoke-test
    ;;
  --verify)
    /usr/bin/open -n "$BUNDLE"
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    echo "PASS: $APP_NAME launched from $BUNDLE"
    ;;
  --logs)
    /usr/bin/open -n "$BUNDLE"
    /usr/bin/log stream --info --predicate 'process == "HyperPilot"'
    ;;
  *)
    /usr/bin/open -n "$BUNDLE"
    echo "Launched $BUNDLE"
    ;;
esac
