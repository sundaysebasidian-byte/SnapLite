import AppKit

@MainActor
final class PreviewWindow: NSWindow {
    private let image: NSImage
    private let saveDirectory: URL
    private let ocrService: OCRService
    private let onClose: () -> Void
    private var markupWindow: MarkupWindow?

    init(image: NSImage, saveDirectory: URL, ocrService: OCRService, onClose: @escaping () -> Void) {
        self.image = image
        self.saveDirectory = saveDirectory
        self.ocrService = ocrService
        self.onClose = onClose
        let size = image.size
        let width = min(max(size.width * 0.55, 480), 1040)
        let height = min(max(size.height * 0.55 + 72, 320), 760)
        super.init(contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        title = "SnapLite · 最近截图"
        isReleasedWhenClosed = false
        contentView = PreviewView(image: image, saveDirectory: saveDirectory, ocrService: ocrService, onMarkup: { [weak self] in
            self?.openMarkup()
        }) { [weak self] in
            self?.togglePinned()
        }
        delegate = self
    }

    private func togglePinned() {
        if level == .floating {
            level = .normal
        } else {
            level = .floating
        }
        (contentView as? PreviewView)?.pinTitle = level == .floating ? "取消置顶" : "置顶"
    }

    private func openMarkup() {
        guard markupWindow == nil else {
            markupWindow?.makeKeyAndOrderFront(nil)
            return
        }
        let window = MarkupWindow(image: image, saveDirectory: saveDirectory) { [weak self] in
            self?.markupWindow = nil
        }
        markupWindow = window
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

}

extension PreviewWindow: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        markupWindow?.close()
        onClose()
    }
}

@MainActor
private final class PreviewView: NSView {
    private let image: NSImage
    private let saveDirectory: URL
    private let ocrService: OCRService
    private let onMarkup: () -> Void
    private let onTogglePin: () -> Void
    private let imageView = NSImageView()
    private let status = NSTextField(labelWithString: "已复制到剪贴板")
    private let pin = NSButton(title: "置顶", target: nil, action: nil)
    private let markup = NSButton(title: "标注", target: nil, action: nil)
    private let ocr = NSButton(title: "OCR", target: nil, action: nil)

    var pinTitle: String {
        get { pin.title }
        set { pin.title = newValue }
    }

    init(image: NSImage, saveDirectory: URL, ocrService: OCRService, onMarkup: @escaping () -> Void, onTogglePin: @escaping () -> Void) {
        self.image = image
        self.saveDirectory = saveDirectory
        self.ocrService = ocrService
        self.onMarkup = onMarkup
        self.onTogglePin = onTogglePin
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        setup()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setup() {
        imageView.image = image
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 8
        imageView.layer?.masksToBounds = true
        addSubview(imageView)

        status.textColor = .secondaryLabelColor
        status.font = NSFont.systemFont(ofSize: 12)
        addSubview(status)

        let save = NSButton(title: "保存 PNG", target: self, action: #selector(saveImage))
        save.bezelStyle = .rounded
        addSubview(save)
        let copy = NSButton(title: "复制", target: self, action: #selector(copyImage))
        copy.bezelStyle = .rounded
        addSubview(copy)
        pin.target = self
        pin.action = #selector(togglePinned)
        pin.bezelStyle = .rounded
        addSubview(pin)
        markup.target = self
        markup.action = #selector(openMarkup)
        markup.bezelStyle = .rounded
        addSubview(markup)
        ocr.target = self
        ocr.action = #selector(runOCR)
        ocr.bezelStyle = .rounded
        addSubview(ocr)

        [imageView, status, save, copy, pin, markup, ocr].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            imageView.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            imageView.bottomAnchor.constraint(equalTo: save.topAnchor, constant: -16),
            save.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            save.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            pin.trailingAnchor.constraint(equalTo: markup.leadingAnchor, constant: -8),
            pin.bottomAnchor.constraint(equalTo: save.bottomAnchor),
            markup.trailingAnchor.constraint(equalTo: ocr.leadingAnchor, constant: -8),
            markup.bottomAnchor.constraint(equalTo: save.bottomAnchor),
            ocr.trailingAnchor.constraint(equalTo: copy.leadingAnchor, constant: -8),
            ocr.bottomAnchor.constraint(equalTo: save.bottomAnchor),
            copy.trailingAnchor.constraint(equalTo: save.leadingAnchor, constant: -8),
            copy.bottomAnchor.constraint(equalTo: save.bottomAnchor),
            status.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            status.centerYAnchor.constraint(equalTo: save.centerYAnchor)
        ])
    }

    @objc private func copyImage() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        status.stringValue = "已复制到剪贴板"
    }

    @objc private func togglePinned() { onTogglePin() }

    @objc private func openMarkup() { onMarkup() }

    @objc private func runOCR() {
        let text = ocrService.recognizeText(in: image)
        guard !text.isEmpty else {
            status.stringValue = "没有识别到文字"
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        status.stringValue = "OCR 文字已复制"
        let alert = NSAlert()
        alert.messageText = "OCR 结果"
        alert.informativeText = text
        alert.addButton(withTitle: "完成")
        alert.runModal()
    }

    @objc private func saveImage() {
        let url = saveDirectory.appendingPathComponent("SnapLite-\(Self.timestamp()).png")
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        do {
            try png.write(to: url, options: .atomic)
            try png.write(to: saveDirectory.appendingPathComponent("last.png"), options: .atomic)
            status.stringValue = "已保存到 Pictures/SnapLite"
        } catch {
            status.stringValue = "保存失败：\(error.localizedDescription)"
        }
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}
