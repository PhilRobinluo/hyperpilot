#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="HyperPilot"
BUNDLE_SRC="$ROOT/dist/$APP_NAME.app"
BUNDLE_DST="/Applications/$APP_NAME.app"
LABEL="club.luolaoshi.hyperpilot"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_DIR="$HOME/.config/hyperpilot"

cd "$ROOT"
mkdir -p "$ROOT/dist" "$ROOT/.build"
touch "$ROOT/dist/.metadata_never_index" "$ROOT/.build/.metadata_never_index"

echo "==> Building HyperPilot"
swift test
"$ROOT/script/build_and_run.sh" --smoke-test
swift build -c release --product HyperPilotSelfTest

echo "==> Installing to $BUNDLE_DST"
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  pkill -x "$APP_NAME" || true
  sleep 0.5
fi

rm -rf "$BUNDLE_DST"
cp -R "$BUNDLE_SRC" "$BUNDLE_DST"
xattr -cr "$BUNDLE_DST"
/usr/bin/codesign --force --deep --sign - --identifier "$LABEL" --requirements '=designated => identifier "club.luolaoshi.hyperpilot"' "$BUNDLE_DST" >/dev/null
rm -rf "$BUNDLE_SRC"
touch "$ROOT/dist/.metadata_never_index"

mkdir -p "$HOME/Library/LaunchAgents" "$LOG_DIR"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>$BUNDLE_DST</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <false/>
  <key>StandardOutPath</key>
  <string>$LOG_DIR/launchd.out.log</string>
  <key>StandardErrorPath</key>
  <string>$LOG_DIR/launchd.err.log</string>
</dict>
</plist>
PLIST

echo "==> Loading LaunchAgent"
launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
launchctl enable "gui/$(id -u)/$LABEL"
launchctl kickstart -k "gui/$(id -u)/$LABEL"
/usr/bin/open "$BUNDLE_DST"
sleep 1

if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  echo "PASS: HyperPilot is running"
else
  echo "FAIL: HyperPilot is not running" >&2
  exit 1
fi

echo "==> Signature"
codesign -dv --verbose=2 "$BUNDLE_DST" 2>&1 | sed -n '1,40p'

echo "==> Recent status"
tail -n 20 "$LOG_DIR/status.log" 2>/dev/null || true

echo
echo "Installed. If macOS asks for Accessibility/Input Monitoring permission, approve HyperPilot.app."
echo "App path: $BUNDLE_DST"
echo "Diagnostic: $ROOT/script/diagnose.sh"
echo "Self-test: $ROOT/script/self_test.sh"
