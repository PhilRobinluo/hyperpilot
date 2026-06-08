#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="HyperPilot"
BUNDLE="$ROOT/dist/$APP_NAME.app"

if [[ ! -x "$BUNDLE/Contents/MacOS/$APP_NAME" ]]; then
  echo "Missing built app: $BUNDLE" >&2
  echo "Run ./script/build_and_run.sh --verify once first." >&2
  exit 1
fi

if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  pkill -x "$APP_NAME" || true
  sleep 0.5
fi

/usr/bin/open -n "$BUNDLE"
sleep 1
pgrep -x "$APP_NAME" >/dev/null
echo "PASS: opened existing $BUNDLE without rebuilding"
