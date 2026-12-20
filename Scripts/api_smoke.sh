#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}/.."
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
cat > "$TMP_DIR/ocr.swift" <<'SWIFT'
import AppKit
@main
@MainActor
struct OCRSmoke {
    static func main() {
        let image = NSImage(size: NSSize(width: 560, height: 140))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 560, height: 140).fill()
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 40), .foregroundColor: NSColor.black]
        ("SnapLite OCR 123").draw(at: NSPoint(x: 20, y: 45), withAttributes: attributes)
        image.unlockFocus()
        let text = OCRService().recognizeText(in: image)
        print(text)
        exit(text.isEmpty ? 1 : 0)
    }
}
SWIFT
swiftc -parse-as-library "$ROOT/Sources/SnapLite/OCRService.swift" "$TMP_DIR/ocr.swift" -framework AppKit -framework Vision -o "$TMP_DIR/ocr"
"$TMP_DIR/ocr" | grep -F 'SnapLite OCR 123' >/dev/null
cat > "$TMP_DIR/video.swift" <<'SWIFT'
import Foundation
@main
@MainActor
struct VideoSmoke {
    static func main() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SnapLiteVideoSmoke", isDirectory: true)
        let recorder = VideoRecorder(directory: directory)
        print("recording=\(recorder.isRecording)")
        exit(recorder.isRecording ? 1 : 0)
    }
}
SWIFT
swiftc -parse-as-library "$ROOT/Sources/SnapLite/VideoRecorder.swift" "$TMP_DIR/video.swift" -framework AppKit -framework AVFoundation -framework ScreenCaptureKit -o "$TMP_DIR/video"
"$TMP_DIR/video" | grep -F 'recording=false' >/dev/null
cat > "$TMP_DIR/stitch.swift" <<'SWIFT'
import AppKit
@main
@MainActor
struct StitchSmoke {
    static func main() {
        let first = NSImage(size: NSSize(width: 100, height: 100))
        let second = NSImage(size: NSSize(width: 100, height: 100))
        guard let output = ScrollImageAssembler.stitch([first, second]), output.size.height == 175 else { exit(1) }
        print("stitched=\(Int(output.size.width))x\(Int(output.size.height))")
    }
}
SWIFT
swiftc -parse-as-library "$ROOT/Sources/SnapLite/ScrollImageAssembler.swift" "$TMP_DIR/stitch.swift" -framework AppKit -o "$TMP_DIR/stitch"
"$TMP_DIR/stitch" | grep -F 'stitched=100x175' >/dev/null
printf '%s\n' 'Vision OCR, AVFoundation API, and scroll stitching smoke passed'
