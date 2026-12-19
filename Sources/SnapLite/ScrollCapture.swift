import AppKit

@MainActor
final class ScrollCaptureSession {
    private let captureService: CaptureService
    private let rect: CGRect
    private var images: [NSImage] = []
    private let onFinish: (NSImage) -> Void
    private let onCancel: () -> Void
    private var panel: ScrollCapturePanel?

    init(rect: CGRect, captureService: CaptureService, onFinish: @escaping (NSImage) -> Void, onCancel: @escaping () -> Void) {
        self.rect = rect
        self.captureService = captureService
        self.onFinish = onFinish
        self.onCancel = onCancel
    }

    func start() {
        guard let first = captureService.capture(rect: rect) else {
            onCancel()
            return
        }
        images = [first]
        showPanel()
    }

    private func showPanel() {
        let panel = ScrollCapturePanel(count: images.count, onContinue: { [weak self] in self?.captureNext() }, onFinish: { [weak self] in self?.finish() }, onCancel: { [weak self] in self?.cancel() })
        self.panel = panel
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    private func captureNext() {
        guard let image = captureService.capture(rect: rect) else { return }
        images.append(image)
        panel?.count = images.count
    }

    private func finish() {
        panel?.dismissWithoutCancel()
        guard let stitched = stitch(images) else {
            onCancel()
            return
        }
        onFinish(stitched)
    }

    private func cancel() {
        panel?.close()
        onCancel()
    }

    private func stitch(_ images: [NSImage]) -> NSImage? {
        guard let first = images.first, images.count > 0 else { return nil }
        let overlap: CGFloat = min(80, first.size.height / 4)
        let width = images.map(\.size.width).max() ?? first.size.width
        let totalHeight = images.reduce(CGFloat.zero) { $0 + $1.size.height } - overlap * CGFloat(max(0, images.count - 1))
        let output = NSImage(size: CGSize(width: width, height: totalHeight))
        output.lockFocus()
        var y = totalHeight
        for image in images {
            y -= image.size.height
            image.draw(in: CGRect(x: (width - image.size.width) / 2, y: y, width: image.size.width, height: image.size.height), from: .zero, operation: .copy, fraction: 1)
            y += overlap
        }
        output.unlockFocus()
        return output
    }
}

@MainActor
final class ScrollCapturePanel: NSPanel {
    private let onContinue: () -> Void
    private let onFinish: () -> Void
    private let onCancel: () -> Void
    private var suppressCancel = false
    private let countLabel = NSTextField(labelWithString: "已捕获 1 段")

    var count: Int = 1 {
        didSet { countLabel.stringValue = "已捕获 \(count) 段" }
    }

    init(count: Int, onContinue: @escaping () -> Void, onFinish: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.onContinue = onContinue
        self.onFinish = onFinish
        self.onCancel = onCancel
        super.init(contentRect: CGRect(x: 0, y: 0, width: 330, height: 112), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        self.count = count
        title = "滚动截图"
        isFloatingPanel = true
        level = .floating
        becomesKeyOnlyIfNeeded = false
        let view = NSView()
        contentView = view
        countLabel.alignment = .center
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(countLabel)
        let hint = NSTextField(labelWithString: "滚动页面后点击继续，完成后点击拼接")
        hint.font = NSFont.systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)
        let next = NSButton(title: "继续滚动", target: self, action: #selector(continueCapture))
        next.bezelStyle = .rounded
        next.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(next)
        let finish = NSButton(title: "完成拼接", target: self, action: #selector(finishCapture))
        finish.bezelStyle = .rounded
        finish.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(finish)
        NSLayoutConstraint.activate([
            countLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            countLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hint.topAnchor.constraint(equalTo: countLabel.bottomAnchor, constant: 2),
            hint.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            next.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            next.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
            finish.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            finish.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12)
        ])
    }

    @objc private func continueCapture() { onContinue() }
    @objc private func finishCapture() {
        suppressCancel = true
        onFinish()
    }

    func dismissWithoutCancel() {
        suppressCancel = true
        super.close()
    }

    override func close() {
        if !suppressCancel { onCancel() }
        super.close()
    }
}
