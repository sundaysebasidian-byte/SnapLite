import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hotkeyMonitor: Any?
    private var localHotkeyMonitor: Any?
    private let captureService = CaptureService()
    private var previewWindow: PreviewWindow?
    private var overlayWindows: [CaptureOverlayWindow] = []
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
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "SnapLite")
        statusItem.button?.toolTip = "SnapLite"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "区域截图  ⇧⌘2", action: #selector(startSelection), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "全屏截图  ⇧⌘3", action: #selector(captureFullScreen), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "当前窗口截图", action: #selector(captureActiveWindow), keyEquivalent: ""))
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

    private func present(image: NSImage) {
        persist(image)
        let window = PreviewWindow(image: image, saveDirectory: preferences.saveDirectory) { [weak self] in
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
        alert.informativeText = "截图默认保存到 ~/Pictures/SnapLite。截图后会自动复制到剪贴板。快捷键是 ⇧⌘2 区域截图、⇧⌘3 全屏截图。"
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
