#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="/Applications/HyperPilot.app"
APP_BIN="$APP/Contents/MacOS/HyperPilot"
CONFIG="$HOME/.config/hyperpilot/config.json"
LOG="$HOME/.config/hyperpilot/status.log"
cd "$ROOT"

if [[ -x "$APP_BIN" ]]; then
  if ! command -v jq >/dev/null 2>&1; then
    echo "FAIL: jq is required to run the installed-app self-test"
    exit 2
  fi

  "$APP_BIN" --smoke-test >/dev/null

  backup="$(mktemp)"
  cp "$CONFIG" "$backup"
  was_running=0
  if pgrep -x HyperPilot >/dev/null 2>&1; then
    was_running=1
  fi

  cleanup() {
    pkill -x HyperPilot >/dev/null 2>&1 || true
    cp "$backup" "$CONFIG"
    rm -f "$backup"
    if [[ "$was_running" == "1" ]]; then
      /usr/bin/open "$APP" >/dev/null 2>&1 || true
    fi
  }
  trap cleanup EXIT

  tmp="$(mktemp)"
  jq '.enabled = true | .hyperKey = "none" | .hyperMode = "disabled" | .bindings = (.bindings | map(select(.trigger | startswith("hyper+"))))' "$CONFIG" > "$tmp"
  mv "$tmp" "$CONFIG"
  pkill -x HyperPilot >/dev/null 2>&1 || true
  sleep 0.3

  before=0
  if [[ -f "$LOG" ]]; then
    before="$(wc -c < "$LOG" | tr -d ' ')"
  fi

  if "$APP_BIN" --event-self-test >/dev/null 2>&1; then
    delta="$(tail -c +"$((before + 1))" "$LOG" 2>/dev/null || true)"
    if ! grep -q "自测通过：Karabiner Hyper chord" <<<"$delta"; then
      echo "FAIL: HyperPilot app event self-test exited without success log"
      echo "$delta"
      exit 1
    fi
    echo "PASS: HyperPilot received simulated Karabiner Hyper chord"
    tail -n 8 "$LOG"
    exit 0
  fi

  echo "FAIL: HyperPilot app event self-test failed"
  [[ -f "$LOG" ]] && tail -c +"$((before + 1))" "$LOG"
  exit 1
fi

swift build -c release --product HyperPilotSelfTest >/dev/null
"$ROOT/.build/release/HyperPilotSelfTest"
