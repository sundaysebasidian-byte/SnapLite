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

    private func copyToPasteboard(_ image: NSImage) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }
}
