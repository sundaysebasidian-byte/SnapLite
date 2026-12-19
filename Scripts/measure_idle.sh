#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}/.."
APP="$ROOT/outputs/SnapLite.app"
[[ -x "$APP/Contents/MacOS/SnapLite" ]] || { echo "build the app first" >&2; exit 1; }
defaults write com.snaplite.app SnapLite.hasShownWelcome -bool YES
open -g "$APP"
PID=""
for _ in {1..50}; do
  PID=$(pgrep -f "SnapLite.app/Contents/MacOS/SnapLite" | head -1 || true)
  [[ -n "$PID" ]] && break
  sleep 0.1
done
[[ -n "$PID" ]] || { echo "SnapLite did not start" >&2; exit 1; }
trap 'kill "$PID" 2>/dev/null || true' EXIT
sleep 1
printf '%s\n' 'sample,cpu_percent,rss_kb'
for i in {1..10}; do
  read cpu rss <<<"$(ps -p "$PID" -o %cpu= -o rss= | awk '{print $1, $2}')"
  printf '%s,%s,%s\n' "$i" "$cpu" "$rss"
  sleep 0.5
done
