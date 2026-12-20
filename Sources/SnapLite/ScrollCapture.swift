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
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard let first = await self.captureService.capture(rect: self.rect) else {
                self.onCancel()
                return
            }
            self.images = [first]
            self.showPanel()
        }
    }

    private func showPanel() {
        let panel = ScrollCapturePanel(count: images.count, onContinue: { [weak self] in self?.captureNext() }, onFinish: { [weak self] in self?.finish() }, onCancel: { [weak self] in self?.cancel() })
        self.panel = panel
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    private func captureNext() {
        Task { @MainActor [weak self] in
            guard let self, let image = await self.captureService.capture(rect: self.rect) else { return }
            self.images.append(image)
            self.panel?.count = self.images.count
        }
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
        ScrollImageAssembler.stitch(images)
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
