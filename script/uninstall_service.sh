#!/usr/bin/env bash
set -euo pipefail

LABEL="club.luolaoshi.hyperpilot"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
APP="/Applications/HyperPilot.app"

launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
pkill -x HyperPilot >/dev/null 2>&1 || true
rm -f "$PLIST"
rm -rf "$APP"
echo "Removed HyperPilot service and app bundle. User config remains at ~/.config/hyperpilot/"
