import AppKit
import CoreGraphics
@preconcurrency import ScreenCaptureKit

@MainActor
final class CaptureService {
    func capture(rect: CGRect) async -> NSImage? {
        if #available(macOS 15.2, *), let image = await captureScreenCaptureKit(rect: rect) {
            let result = NSImage(cgImage: image, size: rect.size)
            copyToPasteboard(result)
            return result
        }
        guard let cgImage = captureWithCoreGraphics(rect: rect) else { return nil }
        let result = NSImage(cgImage: cgImage, size: rect.size)
        copyToPasteboard(result)
        return result
    }

    func captureActiveWindow() async -> NSImage? {
        if #available(macOS 14.0, *), let image = await captureActiveWindowWithScreenCaptureKit() {
            let result = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
            copyToPasteboard(result)
            return result
        }
        guard let cgImage = captureActiveWindowWithCoreGraphics() else { return nil }
        let result = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        copyToPasteboard(result)
        return result
    }

    @available(macOS 15.2, *)
    private func captureScreenCaptureKit(rect: CGRect) async -> CGImage? {
        await withCheckedContinuation { continuation in
            SCScreenshotManager.captureImage(in: rect) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    @available(macOS 14.0, *)
    private func captureActiveWindowWithScreenCaptureKit() async -> CGImage? {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return nil }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let window = content.windows.first(where: {
                $0.windowLayer == 0 && $0.owningApplication?.processID == frontmost.processIdentifier
            }) else { return nil }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let configuration = SCStreamConfiguration()
            configuration.width = max(1, Int(window.frame.width))
            configuration.height = max(1, Int(window.frame.height))
            configuration.showsCursor = false
            return await withCheckedContinuation { continuation in
                SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) { image, _ in
                    continuation.resume(returning: image)
                }
            }
        } catch {
            return nil
        }
    }

    private func captureWithCoreGraphics(rect: CGRect) -> CGImage? {
        // Fallback for macOS 13 and 14 where ScreenCaptureKit region capture is unavailable.
        CGWindowListCreateImage(rect, .optionOnScreenOnly, kCGNullWindowID, [.boundsIgnoreFraming, .bestResolution])
    }

    private func captureActiveWindowWithCoreGraphics() -> CGImage? {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return nil }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let pid = frontmost.processIdentifier
        for window in windows {
            guard let ownerPID = window[kCGWindowOwnerPID as String] as? Int32, ownerPID == pid,
                  let layer = window[kCGWindowLayer as String] as? Int, layer == 0,
                  let windowID = window[kCGWindowNumber as String] as? UInt32 else { continue }
            if let image = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(windowID), [.boundsIgnoreFraming, .bestResolution]) {
                return image
            }
        }
        return nil
    }

    private func copyToPasteboard(_ image: NSImage) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }
}
