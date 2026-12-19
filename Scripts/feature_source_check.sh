#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}/.."
APP="$ROOT/outputs/SnapLite.app/Contents/MacOS/SnapLite"
[[ -x "$APP" ]] || { echo "build the app first" >&2; exit 1; }
for symbol in 'MarkupWindow' 'OCRService' 'ScrollCaptureSession' 'VideoRecorder' 'captureDelayedSelection' 'captureScroll' 'toggleVideoRecording'; do
  grep -R "$symbol" "$ROOT/Sources/SnapLite" >/dev/null || { echo "missing feature marker: $symbol" >&2; exit 1; }
done
otool -L "$APP" | grep -E 'AVFoundation|Vision|AppKit' >/dev/null
printf '%s\n' "feature source/link check passed"
