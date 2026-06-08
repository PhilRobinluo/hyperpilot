#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="/Applications/HyperPilot.app"
cd "$ROOT"

if ! pgrep -x HyperPilot >/dev/null 2>&1; then
  /usr/bin/open "$APP"
  sleep 1
fi

swift build -c release --product HyperPilotSelfTest >/dev/null
"$ROOT/.build/release/HyperPilotSelfTest"
