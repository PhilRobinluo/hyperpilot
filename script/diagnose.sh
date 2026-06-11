#!/usr/bin/env bash
set -euo pipefail

APP="/Applications/HyperPilot.app"
LABEL="club.luolaoshi.hyperpilot"
LOG_DIR="$HOME/.config/hyperpilot"

echo "== HyperPilot process =="
if pids="$(pgrep -x HyperPilot 2>/dev/null)"; then
  for pid in $pids; do
    ps -p "$pid" -o pid=,comm=,args=
  done
else
  echo "No HyperPilot app process"
fi
echo
echo "Expected running app path:"
echo "  /Applications/HyperPilot.app/Contents/MacOS/HyperPilot"

echo
echo "== App bundle =="
ls -ld "$APP" "$APP/Contents/MacOS/HyperPilot" 2>/dev/null || true

echo
echo "== Signature =="
if [[ -d "$APP" ]]; then
  codesign -dv --verbose=4 "$APP" 2>&1 | sed -n '1,80p'
fi

echo
echo "== LaunchAgent =="
launchctl print "gui/$(id -u)/$LABEL" 2>&1 | sed -n '1,120p' || true

echo
echo "== Status log =="
tail -n 80 "$LOG_DIR/status.log" 2>/dev/null || echo "no status log"

echo
echo "== Launchd logs =="
tail -n 40 "$LOG_DIR/launchd.out.log" 2>/dev/null || true
tail -n 40 "$LOG_DIR/launchd.err.log" 2>/dev/null || true
