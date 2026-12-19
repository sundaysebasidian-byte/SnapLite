import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hotkeyMonitor: Any?
    private var localHotkeyMonitor: Any?
    private let captureService = CaptureService()
    private let ocrService = OCRService()
    private var previewWindow: PreviewWindow?
    private var overlayWindows: [CaptureOverlayWindow] = []
    private var scrollSession: ScrollCaptureSession?
    private var delayedTimer: Timer?
    private var delayedRemaining = 0
    private var videoRecorder: VideoRecorder?
    private var recordMenuItem: NSMenuItem?
    private let preferences = Preferences()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        installHotkeys()
        showWelcomeIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let hotkeyMonitor { NSEvent.removeMonitor(hotkeyMonitor) }
        if let localHotkeyMonitor { NSEvent.removeMonitor(localHotkeyMonitor) }
        delayedTimer?.invalidate()
        videoRecorder?.stop()
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "SnapLite")
        statusItem.button?.toolTip = "SnapLite"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "区域截图  ⇧⌘2", action: #selector(startSelection), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "全屏截图  ⇧⌘3", action: #selector(captureFullScreen), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "当前窗口截图", action: #selector(captureActiveWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "延时区域截图  3 秒", action: #selector(captureDelayedSelection), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "滚动截图（手动拼接）", action: #selector(captureScroll), keyEquivalent: ""))
        menu.addItem(.separator())
        recordMenuItem = NSMenuItem(title: "开始录屏", action: #selector(toggleVideoRecording), keyEquivalent: "")
        menu.addItem(recordMenuItem!)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "打开最近截图", action: #selector(openLastCapture), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "偏好设置…", action: #selector(showPreferences), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出 SnapLite", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    private func installHotkeys() {
        hotkeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.contains([.command, .shift]) else { return }
            if event.keyCode == 19 { self.startSelection() } // 2
            if event.keyCode == 20 { self.captureFullScreen() } // 3
        }
        localHotkeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains([.command, .shift]), event.keyCode == 19 { self.startSelection(); return nil }
            if flags.contains([.command, .shift]), event.keyCode == 20 { self.captureFullScreen(); return nil }
            return event
        }
    }

    @objc private func startSelection() {
        guard overlayWindows.isEmpty else { return }
        overlayWindows = NSScreen.screens.map { screen in
            let overlay = CaptureOverlayWindow(screen: screen) { [weak self] rect in
                self?.finishSelection(rect: rect)
            } cancel: { [weak self] in
                self?.cancelSelection()
            }
            overlay.orderFrontRegardless()
            return overlay
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func finishSelection(rect: CGRect) {
        cancelSelection()
        guard rect.width > 4, rect.height > 4 else { return }
        guard let image = captureService.capture(rect: rect) else {
            showPermissionHintIfNeeded()
            return
        }
        present(image: image)
    }

    private func cancelSelection() {
        overlayWindows.forEach { $0.orderOut(nil) }
        overlayWindows.removeAll(keepingCapacity: true)
    }

    @objc private func captureFullScreen() {
        guard let screen = NSScreen.main,
              let image = captureService.capture(rect: screen.frame) else {
            showPermissionHintIfNeeded()
            return
        }
        present(image: image)
    }

    @objc private func captureActiveWindow() {
        guard let image = captureService.captureActiveWindow() else {
            showPermissionHintIfNeeded()
            return
        }
        present(image: image)
    }

    @objc private func captureDelayedSelection() {
        delayedTimer?.invalidate()
        delayedRemaining = 3
        statusItem.button?.title = "3"
        delayedTimer = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(updateDelayedSelection), userInfo: nil, repeats: true)
    }

    @objc private func updateDelayedSelection() {
        delayedRemaining -= 1
        if delayedRemaining <= 0 {
            delayedTimer?.invalidate()
            delayedTimer = nil
            statusItem.button?.title = ""
            startSelection()
        } else {
            statusItem.button?.title = "\(delayedRemaining)"
        }
    }

    @objc private func captureScroll() {
        guard overlayWindows.isEmpty else { return }
        overlayWindows = NSScreen.screens.map { screen in
            let overlay = CaptureOverlayWindow(screen: screen) { [weak self] rect in
                self?.finishScrollSelection(rect: rect)
            } cancel: { [weak self] in
                self?.cancelSelection()
            }
            overlay.orderFrontRegardless()
            return overlay
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func finishScrollSelection(rect: CGRect) {
        cancelSelection()
        guard rect.width > 4, rect.height > 4 else { return }
        let session = ScrollCaptureSession(rect: rect, captureService: captureService) { [weak self] image in
            self?.scrollSession = nil
            self?.present(image: image)
        } onCancel: { [weak self] in
            self?.scrollSession = nil
            self?.showPermissionHintIfNeeded()
        }
        scrollSession = session
        session.start()
    }

    @objc private func toggleVideoRecording() {
        if let videoRecorder, videoRecorder.isRecording {
            videoRecorder.stop()
            return
        }
        if #available(macOS 10.15, *), !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            showPermissionHintIfNeeded()
            return
        }
        let recorder = VideoRecorder(directory: preferences.videoDirectory)
        guard recorder.start(onFinish: { [weak self] url in
            self?.recordMenuItem?.title = "开始录屏"
            self?.videoRecorder = nil
            if let url {
                self?.showRecordingFinished(url)
            }
        }) else {
            showRecordingError()
            return
        }
        videoRecorder = recorder
        recordMenuItem?.title = "停止录屏"
    }

    private func showRecordingFinished(_ url: URL) {
        let alert = NSAlert()
        alert.messageText = "录屏已保存"
        alert.informativeText = url.path
        alert.addButton(withTitle: "打开文件")
        alert.addButton(withTitle: "完成")
        if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(url) }
    }

    private func showRecordingError() {
        let alert = NSAlert()
        alert.messageText = "无法开始录屏"
        alert.informativeText = "请确认 SnapLite 已获得屏幕录制权限，且没有其他录屏会话占用屏幕输入。"
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    private func present(image: NSImage) {
        persist(image)
        let window = PreviewWindow(image: image, saveDirectory: preferences.saveDirectory, ocrService: ocrService) { [weak self] in
            self?.previewWindow = nil
        }
        previewWindow = window
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func persist(_ image: NSImage) {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        let url = preferences.saveDirectory.appendingPathComponent("last.png")
        try? png.write(to: url, options: .atomic)
    }

    private func showPermissionHintIfNeeded() {
        guard #available(macOS 10.15, *), !CGPreflightScreenCaptureAccess() else { return }
        let alert = NSAlert()
        alert.messageText = "需要屏幕录制权限"
        alert.informativeText = "请在系统设置 → 隐私与安全性 → 屏幕录制中允许 SnapLite，然后再次尝试截图。"
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func openLastCapture() {
        guard let url = preferences.lastCaptureURL,
              let image = NSImage(contentsOf: url) else { return }
        present(image: image)
    }

    @objc private func showPreferences() {
        let alert = NSAlert()
        alert.messageText = "SnapLite 偏好设置"
        alert.informativeText = "截图默认保存到 ~/Pictures/SnapLite，录屏保存到 ~/Movies/SnapLite。支持标注、OCR、延时截图、滚动截图和录屏。快捷键是 ⇧⌘2 区域截图、⇧⌘3 全屏截图。"
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func showWelcomeIfNeeded() {
        guard !preferences.hasShownWelcome else { return }
        preferences.hasShownWelcome = true
        DispatchQueue.main.async { [weak self] in
            self?.showPreferences()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
