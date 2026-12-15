#!/bin/bash
# Build, then (re)start Upstager. The app writes its own log to ~/Library/Logs/upstager.log.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
APP="${UPSTAGER_APP:-$HOME/Applications/Upstager.app}"
if pkill -x Upstager 2>/dev/null; then
    for _ in $(seq 50); do pgrep -x Upstager >/dev/null || break; sleep 0.1; done
fi
LOG="$HOME/Library/Logs/upstager.log"
# Launch through LaunchServices so it runs in the desktop session (also from ssh).
open -g "$APP"
sleep 1.5
pgrep -x Upstager >/dev/null && echo "running; log: $LOG" || { echo "not running; log:"; tail -20 "$LOG"; exit 1; }
