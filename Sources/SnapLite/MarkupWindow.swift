import AppKit

@MainActor
final class MarkupWindow: NSWindow {
    private let canvas: MarkupCanvasView
    private let onClose: () -> Void
    private var didNotifyClose = false

    init(image: NSImage, saveDirectory: URL, onClose: @escaping () -> Void) {
        self.onClose = onClose
        canvas = MarkupCanvasView(image: image, saveDirectory: saveDirectory)
        super.init(contentRect: CGRect(x: 0, y: 0, width: min(max(image.size.width * 0.65, 620), 1200), height: min(max(image.size.height * 0.65 + 64, 400), 820)), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        title = "SnapLite · 标注"
        isReleasedWhenClosed = false
        contentView = canvas
        delegate = self
    }

    override func close() {
        notifyClose()
        super.close()
    }

    private func notifyClose() {
        guard !didNotifyClose else { return }
        didNotifyClose = true
        onClose()
    }
}

extension MarkupWindow: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) { notifyClose() }
}

@MainActor
private final class MarkupCanvasView: NSView {
    private struct Stroke {
        let points: [CGPoint]
        let color: NSColor
        let width: CGFloat
    }

    private let image: NSImage
    private let saveDirectory: URL
    private var strokes: [Stroke] = []
    private var currentPoints: [CGPoint] = []
    private let status = NSTextField(labelWithString: "拖动鼠标进行红色标注")
    private let undoButton = NSButton(title: "撤销", target: nil, action: nil)
    private let saveButton = NSButton(title: "保存 PNG", target: nil, action: nil)
    private let copyButton = NSButton(title: "复制", target: nil, action: nil)

    init(image: NSImage, saveDirectory: URL) {
        self.image = image
        self.saveDirectory = saveDirectory
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        status.textColor = .secondaryLabelColor
        status.font = NSFont.systemFont(ofSize: 12)
        addSubview(status)
        undoButton.bezelStyle = .rounded
        undoButton.target = self
        undoButton.action = #selector(undo)
        addSubview(undoButton)
        saveButton.bezelStyle = .rounded
        saveButton.target = self
        saveButton.action = #selector(save)
        addSubview(saveButton)
        copyButton.bezelStyle = .rounded
        copyButton.target = self
        copyButton.action = #selector(copyImage)
        addSubview(copyButton)
        [status, undoButton, saveButton, copyButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            status.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            status.centerYAnchor.constraint(equalTo: saveButton.centerYAnchor),
            saveButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            saveButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            copyButton.trailingAnchor.constraint(equalTo: saveButton.leadingAnchor, constant: -8),
            copyButton.bottomAnchor.constraint(equalTo: saveButton.bottomAnchor),
            undoButton.trailingAnchor.constraint(equalTo: copyButton.leadingAnchor, constant: -8),
            undoButton.bottomAnchor.constraint(equalTo: saveButton.bottomAnchor)
        ])
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let contentRect = imageRect()
        image.draw(in: contentRect, from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: contentRect).addClip()
        drawStrokes(strokes)
        if !currentPoints.isEmpty { drawStrokes([Stroke(points: currentPoints, color: .systemRed, width: 4)]) }
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard imageRect().contains(point) else { return }
        currentPoints = [point]
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard !currentPoints.isEmpty else { return }
        currentPoints.append(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        currentPoints.append(convert(event.locationInWindow, from: nil))
        if currentPoints.count > 1 { strokes.append(Stroke(points: currentPoints, color: .systemRed, width: 4)) }
        currentPoints.removeAll(keepingCapacity: true)
        needsDisplay = true
    }

    private func drawStrokes(_ values: [Stroke]) {
        for stroke in values {
            guard stroke.points.count > 1 else { continue }
            stroke.color.setStroke()
            let path = NSBezierPath()
            path.lineWidth = stroke.width
            path.lineCapStyle = .round
            path.move(to: stroke.points[0])
            for point in stroke.points.dropFirst() { path.line(to: point) }
            path.stroke()
        }
    }

    @objc private func undo() {
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        needsDisplay = true
    }

    @objc private func copyImage() {
        let rendered = renderImage()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([rendered])
        status.stringValue = "已复制标注图"
    }

    @objc private func save() {
        let url = saveDirectory.appendingPathComponent("SnapLite-markup-\(Self.timestamp()).png")
        guard writePNG(renderImage(), to: url) else {
            status.stringValue = "保存失败"
            return
        }
        _ = writePNG(renderImage(), to: saveDirectory.appendingPathComponent("last.png"))
        status.stringValue = "已保存标注图"
    }

    private func renderImage() -> NSImage {
        let output = NSImage(size: image.size)
        output.lockFocus()
        image.draw(in: CGRect(origin: .zero, size: image.size), from: .zero, operation: .copy, fraction: 1)
        let imageRect = imageRect()
        let scaleX = image.size.width / imageRect.width
        let scaleY = image.size.height / imageRect.height
        for stroke in strokes {
            guard stroke.points.count > 1 else { continue }
            stroke.color.setStroke()
            let path = NSBezierPath()
            path.lineWidth = stroke.width * (scaleX + scaleY) / 2
            path.lineCapStyle = .round
            let first = stroke.points[0]
            path.move(to: CGPoint(x: (first.x - imageRect.minX) * scaleX, y: (first.y - imageRect.minY) * scaleY))
            for point in stroke.points.dropFirst() {
                path.line(to: CGPoint(x: (point.x - imageRect.minX) * scaleX, y: (point.y - imageRect.minY) * scaleY))
            }
            path.stroke()
        }
        output.unlockFocus()
        return output
    }

    private func imageRect() -> CGRect {
        let available = CGRect(x: 20, y: 72, width: max(1, bounds.width - 40), height: max(1, bounds.height - 92))
        let scale = min(available.width / max(image.size.width, 1), available.height / max(image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: available.midX - size.width / 2, y: available.midY - size.height / 2, width: size.width, height: size.height)
    }

    private func writePNG(_ image: NSImage, to url: URL) -> Bool {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}
