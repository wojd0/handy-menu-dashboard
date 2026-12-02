import AppKit
import SwiftUI

final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()

    private(set) var owner: AnyHashable?
    private var onChange: ((NSColor) -> Void)?

    func open(for owner: AnyHashable, color: NSColor, near anchor: NSRect?, onChange: @escaping (NSColor) -> Void) {
        release()
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = color
        self.owner = owner
        self.onChange = onChange
        panel.setTarget(self)
        panel.setAction(#selector(colorDidChange(_:)))
        let anchor = anchor ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        position(panel, near: anchor)
        panel.makeKeyAndOrderFront(nil)
        position(panel, near: anchor)
    }

    func release(_ owner: AnyHashable) {
        guard self.owner == owner else { return }
        release()
    }

    func release() {
        if NSColorPanel.sharedColorPanelExists {
            NSColorPanel.shared.setTarget(nil)
            NSColorPanel.shared.setAction(nil)
        }
        owner = nil
        onChange = nil
    }

    func close() {
        release()
        if NSColorPanel.sharedColorPanelExists {
            NSColorPanel.shared.orderOut(nil)
        }
    }

    static func frame(size: NSSize, near anchor: NSRect, in visibleFrame: NSRect, gap: CGFloat = 4) -> NSRect {
        var frame = NSRect(
            x: anchor.maxX + gap,
            y: anchor.minY - gap - size.height,
            width: size.width,
            height: size.height
        )
        frame.origin.x = max(visibleFrame.minX, min(frame.origin.x, visibleFrame.maxX - frame.width))
        frame.origin.y = max(visibleFrame.minY, min(frame.origin.y, visibleFrame.maxY - frame.height))
        return frame
    }

    private func position(_ panel: NSPanel, near anchor: NSRect) {
        let point = NSPoint(x: anchor.midX, y: anchor.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        panel.setFrame(Self.frame(size: panel.frame.size, near: anchor, in: screen.visibleFrame), display: true)
    }

    @objc private func colorDidChange(_ sender: NSColorPanel) {
        onChange?(sender.color)
    }
}

struct ColorPanelAnchor: NSViewRepresentable {
    final class Reference {
        weak var view: NSView?

        var screenFrame: NSRect? {
            guard let view, let window = view.window else { return nil }
            return window.convertToScreen(view.convert(view.bounds, to: nil))
        }
    }

    let reference: Reference

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        reference.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        reference.view = nsView
    }
}
