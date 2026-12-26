import AppKit

/// A display crop has a top-left origin. AppKit uses global bottom-left coordinates.
/// Leave one point clear for pixel rounding. Never draw inside the source rectangle.
enum OutlineGeometry {
    static func edges(of region: CGRect, on display: CGRect) -> [CGRect] {
        let frame = CGRect(
            x: display.minX + region.minX, y: display.maxY - region.maxY,
            width: region.width, height: region.height
        ).integral.insetBy(dx: -1, dy: -1)
        let thickness: CGFloat = 2
        let outer = frame.insetBy(dx: -thickness, dy: -thickness)
        return [
            CGRect(x: outer.minX, y: outer.minY, width: outer.width, height: thickness),
            CGRect(x: outer.minX, y: frame.maxY, width: outer.width, height: thickness),
            CGRect(x: outer.minX, y: frame.minY, width: thickness, height: frame.height),
            CGRect(x: frame.maxX, y: frame.minY, width: thickness, height: frame.height),
        ].map { $0.intersection(display) }.filter { !$0.isEmpty }
    }
}

@MainActor
final class RecordingOutline {
    private var panels: [NSPanel] = []

    func show(region: CGRect, on screen: NSScreen, paused: Bool) {
        let edges = OutlineGeometry.edges(of: region, on: screen.frame)
        if panels.map(\.frame) != edges {
            hide()
            panels = edges.map { frame in
                let strip = NSPanel(
                    contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered, defer: false)
                strip.isExcludedFromWindowsMenu = true
                strip.hidesOnDeactivate = false
                strip.ignoresMouseEvents = true
                strip.hasShadow = false
                strip.level = .statusBar
                strip.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
                return strip
            }
        }
        for panel in panels {
            panel.backgroundColor = paused ? .systemOrange : .systemRed
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    func hide() {
        for panel in panels { panel.orderOut(nil) }
        panels.removeAll()
    }
}
