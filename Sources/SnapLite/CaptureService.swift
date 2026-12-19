import AppKit
import CoreGraphics

@MainActor
final class CaptureService {
    func capture(rect: CGRect) -> NSImage? {
        if #available(macOS 10.15, *), !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            return nil
        }
        // CGWindowListCreateImage uses a top-left global coordinate space on macOS.
        // The overlay uses the same screen coordinate space, so the rect can be passed directly.
        guard let cgImage = CGWindowListCreateImage(rect, .optionOnScreenOnly, kCGNullWindowID, [.boundsIgnoreFraming, .bestResolution]) else { return nil }
        let image = NSImage(cgImage: cgImage, size: rect.size)
        copyToPasteboard(image)
        return image
    }

    func captureActiveWindow() -> NSImage? {
        if #available(macOS 10.15, *), !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            return nil
        }
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return nil }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let pid = frontmost.processIdentifier
        for window in windows {
            guard let ownerPID = window[kCGWindowOwnerPID as String] as? Int32, ownerPID == pid,
                  let layer = window[kCGWindowLayer as String] as? Int, layer == 0,
                  let windowID = window[kCGWindowNumber as String] as? UInt32 else { continue }
            guard let cgImage = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(windowID), [.boundsIgnoreFraming, .bestResolution]) else { continue }
            let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            copyToPasteboard(image)
            return image
        }
        return nil
    }

    private func copyToPasteboard(_ image: NSImage) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }
}
