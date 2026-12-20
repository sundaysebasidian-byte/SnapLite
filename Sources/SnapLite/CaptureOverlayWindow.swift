import AppKit

@MainActor
final class CaptureOverlayWindow: NSWindow {
    private let overlayView: CaptureOverlayView

    init(screen: NSScreen, onComplete: @escaping (CGRect) -> Void, cancel: @escaping () -> Void) {
        overlayView = CaptureOverlayView(frame: CGRect(origin: .zero, size: screen.frame.size), onComplete: onComplete, cancel: cancel)
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        isOpaque = false
        backgroundColor = .clear
        level = .screenSaver
        hasShadow = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        contentView = overlayView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
private final class CaptureOverlayView: NSView {
    private let onComplete: (CGRect) -> Void
    private let cancel: () -> Void
    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?

    init(frame: CGRect, onComplete: @escaping (CGRect) -> Void, cancel: @escaping () -> Void) {
        self.onComplete = onComplete
        self.cancel = cancel
        super.init(frame: frame)
        wantsLayer = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        NSColor.black.withAlphaComponent(0.28).setFill()
        dirtyRect.fill()
        guard let startPoint, let currentPoint else { return }
        let selection = CGRect(x: min(startPoint.x, currentPoint.x), y: min(startPoint.y, currentPoint.y), width: abs(currentPoint.x - startPoint.x), height: abs(currentPoint.y - startPoint.y))
        NSColor.clear.setFill()
        selection.fill(using: .clear)
        NSColor.systemBlue.withAlphaComponent(0.95).setStroke()
        let path = NSBezierPath(rect: selection)
        path.lineWidth = 2
        path.stroke()
        let label = "\(Int(selection.width)) × \(Int(selection.height))"
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white]
        let textSize = label.size(withAttributes: attributes)
        let labelRect = CGRect(x: selection.minX, y: max(8, selection.minY - textSize.height - 8), width: textSize.width + 16, height: textSize.height + 8)
        NSColor.systemBlue.setFill()
        NSBezierPath(roundedRect: labelRect, xRadius: 6, yRadius: 6).fill()
        label.draw(in: labelRect.insetBy(dx: 8, dy: 4), withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        currentPoint = startPoint
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { startPoint = nil; currentPoint = nil }
        guard let startPoint else { cancel(); return }
        let end = convert(event.locationInWindow, from: nil)
        let localRect = CGRect(x: min(startPoint.x, end.x), y: min(startPoint.y, end.y), width: abs(end.x - startPoint.x), height: abs(end.y - startPoint.y))
        // NSWindow.frame is in the global screen coordinate space.
        let windowOrigin = window?.frame.origin ?? .zero
        onComplete(localRect.offsetBy(dx: windowOrigin.x, dy: windowOrigin.y))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancel() } else { super.keyDown(with: event) }
    }
}
