import AppKit

@MainActor
enum ScrollImageAssembler {
    static func stitch(_ images: [NSImage]) -> NSImage? {
        guard let first = images.first, !images.isEmpty else { return nil }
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
