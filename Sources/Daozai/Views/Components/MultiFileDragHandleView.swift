import SwiftUI
import AppKit

/// Native AppKit drag handle enabling true multi-file drag-out via `NSView.beginDraggingSession`
/// so users can drag multiple selected Shelf items simultaneously into Finder, WeChat, Mail, or Slack.
public struct MultiFileDragHandleView: NSViewRepresentable {
    public let urls: [URL]
    public let label: String
    public let accentColor: NSColor

    public init(urls: [URL], label: String, accentColor: NSColor = NSColor(calibratedRed: 0.64, green: 0.53, blue: 1.0, alpha: 1.0)) {
        self.urls = urls
        self.label = label
        self.accentColor = accentColor
    }

    public func makeNSView(context: Context) -> MultiFileDragNSView {
        let view = MultiFileDragNSView()
        view.urls = urls
        view.label = label
        view.accentColor = accentColor
        return view
    }

    public func updateNSView(_ nsView: MultiFileDragNSView, context: Context) {
        nsView.urls = urls
        nsView.label = label
        nsView.accentColor = accentColor
        nsView.needsDisplay = true
    }
}

public final class MultiFileDragNSView: NSView, NSDraggingSource {
    public var urls: [URL] = []
    public var label: String = ""
    public var accentColor: NSColor = .systemPurple

    private var mouseDownEvent: NSEvent?

    public override var intrinsicContentSize: NSSize {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10, weight: .semibold)]
        let textW = (label as NSString).size(withAttributes: attrs).width
        return NSSize(width: ceil(textW) + 20, height: 20)
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        accentColor.withAlphaComponent(0.88).setFill()
        path.fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let size = (label as NSString).size(withAttributes: attrs)
        let pt = NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
        (label as NSString).draw(at: pt, withAttributes: attrs)
    }

    public override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
    }

    public override func mouseDragged(with event: NSEvent) {
        guard !urls.isEmpty, let down = mouseDownEvent else { return }
        let items: [NSDraggingItem] = urls.enumerated().map { idx, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 32, height: 32)
            let offset = CGFloat(min(idx, 4)) * 4.0
            let frame = NSRect(x: offset, y: offset, width: 32, height: 32)
            item.setDraggingFrame(frame, contents: icon)
            return item
        }
        mouseDownEvent = nil
        beginDraggingSession(with: items, event: down, source: self)
    }

    public func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link] : .copy
    }
}
