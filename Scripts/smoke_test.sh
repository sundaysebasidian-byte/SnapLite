#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}/.."
cd "$ROOT"
swift build -c debug >/dev/null
[[ -x "$ROOT/.build/arm64-apple-macosx/debug/SnapLite" ]]
printf '%s\n' "smoke build passed"
