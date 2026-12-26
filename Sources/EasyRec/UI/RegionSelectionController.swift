import AppKit
import SwiftUI

@MainActor
final class RegionSelectionController {
    private var window: NSWindow?
    private var completion: ((CGRect) -> Void)?
    private var cancellation: (() -> Void)?

    func present(
        on screen: NSScreen, initial: CGRect?, display: String?, scale: Double, maxEdge: Int,
        onSelect: @escaping (CGRect) -> Void,
        onCancel: @escaping () -> Void
    ) {
        completion = onSelect
        cancellation = onCancel
        let window = RegionPanel(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        window.title = localized("框选录制区域", "Select Region")
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        // The system picker can return focus to the previously active app.
        // Keep the overlay visible and interactive through that handoff.
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        let view = RegionSelectionView(
            screen: screen, initial: initial, display: display, scale: scale, maxEdge: maxEdge)
        view.onSelect = { [weak self] rect in
            guard let self else { return }
            let callback = completion
            dismiss()
            callback?(rect)
        }
        view.onCancel = { [weak self] in self?.cancel() }
        window.contentView = view
        self.window = window
        NSApp.unhide(nil)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
    }

    func cancel() {
        let callback = cancellation
        dismiss()
        callback?()
    }

    func dismiss() {
        window?.orderOut(nil)
        window?.close()
        window = nil
        completion = nil
        cancellation = nil
    }
}

private final class RegionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class RegionSelectionView: NSView {
    var onSelect: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private enum Action {
        case draw, move
        case resize(CGPoint)
    }

    private var drag: (action: Action, start: CGPoint, original: CGRect)?
    private var selection = CGRect.zero
    private let bar = NSStackView()
    private let sizeButton = NSButton()
    private let display: String?
    private let sizing: RegionSizing
    private var tools: NSHostingView<RegionTools>?
    private let safeArea: CGRect
    private let ratioPicker = NSSegmentedControl(
        labels: RegionAspect.allCases.map {
            $0 == .free ? localized("自由", "Free") : $0.rawValue
        }, trackingMode: .selectOne, target: nil, action: nil)
    private let reset = NSButton()
    private let confirm = NSButton()
    private var aspect = RegionAspect.free
    private var ratioSource: CGRect?

    init(screen: NSScreen, initial: CGRect?, display: String?, scale: Double, maxEdge: Int) {
        self.display = display
        let bounds = CGRect(origin: .zero, size: screen.frame.size)
        sizing = RegionSizing(bounds: bounds, scale: scale, maxEdge: maxEdge)
        // Keep the controls out of the menu bar, notch and Dock.
        let visible = screen.visibleFrame
        safeArea = CGRect(
            x: visible.minX - screen.frame.minX, y: screen.frame.maxY - visible.maxY,
            width: visible.width, height: visible.height
        ).insetBy(dx: 12, dy: 12)
        super.init(frame: bounds)
        bar.orientation = .horizontal
        bar.alignment = .centerY
        bar.spacing = 8
        bar.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 8)
        bar.appearance = NSAppearance(named: .aqua)
        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor.white.cgColor
        bar.layer?.cornerRadius = 12
        sizeButton.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        sizeButton.bezelStyle = .rounded
        sizeButton.toolTip = localized("设置输出像素尺寸", "Set output size in pixels")
        sizeButton.target = self
        sizeButton.action = #selector(showSize)
        bar.addArrangedSubview(sizeButton)
        let favorites = NSButton(
            title: localized("常用", "Saved"), target: self, action: #selector(showSaved))
        favorites.image = NSImage(systemSymbolName: "bookmark", accessibilityDescription: nil)
        favorites.imagePosition = .imageLeading
        favorites.bezelStyle = .rounded
        favorites.toolTip = localized("常用选区", "Saved Regions")
        favorites.isEnabled = display != nil
        bar.addArrangedSubview(favorites)
        ratioPicker.selectedSegment = 0
        ratioPicker.controlSize = .small
        ratioPicker.toolTip = localized("选区比例", "Aspect Ratio")
        ratioPicker.target = self
        ratioPicker.action = #selector(changeAspect)
        bar.addArrangedSubview(ratioPicker)
        reset.title = localized("重选", "Reset")
        reset.action = #selector(resetSelection)
        reset.target = self
        reset.toolTip = localized(
            "删除当前选区并重新框选（Delete）", "Clear the selection and start again (Delete)")
        let cancel = NSButton(
            title: localized("取消", "Cancel"), target: self, action: #selector(cancelSelection))
        confirm.title = localized("确认", "Confirm")
        confirm.action = #selector(confirmSelection)
        confirm.target = self
        confirm.keyEquivalent = "\r"
        for button in [reset, cancel, confirm] {
            button.bezelStyle = .rounded
            bar.addArrangedSubview(button)
        }
        addSubview(bar)
        selection = initial ?? .zero
        updateControls()
    }

    required init?(coder: NSCoder) { return nil }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private struct Handle {
        let center: CGPoint
        let hitArea: CGRect
        let position: NSCursor.FrameResizePosition
    }

    private var handles: [Handle] {
        guard !selection.isEmpty else { return [] }
        let r = selection
        let radius: CGFloat = 5
        let positions: [(CGFloat, CGFloat, NSCursor.FrameResizePosition)] = [
            (r.minX, r.minY, .topLeft), (r.maxX, r.minY, .topRight),
            (r.minX, r.maxY, .bottomLeft), (r.maxX, r.maxY, .bottomRight),
            (r.midX, r.minY, .top), (r.midX, r.maxY, .bottom),
            (r.minX, r.midY, .left), (r.maxX, r.midY, .right),
        ]
        return positions.map { x, y, position in
            // Separate corner hits from edge hits, even on the smallest selection.
            let width = x == r.midX ? r.width - 2 * radius : 2 * radius
            let height = y == r.midY ? r.height - 2 * radius : 2 * radius
            let area = CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
            return Handle(center: CGPoint(x: x, y: y), hitArea: area, position: position)
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
        if !selection.isEmpty {
            addCursorRect(selection, cursor: .openHand)
            for handle in handles {
                addCursorRect(
                    handle.hitArea.intersection(bounds),
                    cursor: .frameResize(position: handle.position, directions: .all))
            }
        }
        if !bar.isHidden { addCursorRect(bar.frame, cursor: .arrow) }
        if let tools { addCursorRect(tools.frame, cursor: .arrow) }
    }

    override func mouseDown(with event: NSEvent) {
        if tools != nil { return closeTools(nil) }
        window?.makeKey()
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let action: Action
        if let handle = handles.first(where: { $0.hitArea.contains(point) }) {
            action = .resize(handle.center)
        } else if selection.contains(point) {
            action = .move
        } else {
            action = .draw
        }
        ratioSource = nil
        drag = (action, point, selection)
        bar.isHidden = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let point = convert(event.locationInWindow, from: nil)
        let delta = CGSize(width: point.x - drag.start.x, height: point.y - drag.start.y)
        switch drag.action {
        case .draw:
            selection = CaptureRegion.rectangle(
                from: drag.start, to: point, in: bounds, aspect: aspect)
        case .move:
            selection = CaptureRegion.moved(drag.original, by: delta, in: bounds)
        case .resize(let handle):
            selection = CaptureRegion.resized(
                drag.original, handle: handle, by: delta, in: bounds, aspect: aspect)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        mouseDragged(with: event)
        if selection.width < CaptureRegion.minimumSide
            || selection.height < CaptureRegion.minimumSide
        {
            selection = drag.original
        }
        self.drag = nil
        updateControls()
    }

    @objc private func showSize() { showTools(.size) }
    @objc private func showSaved() { showTools(.saved) }

    private func showTools(_ page: RegionTools.Page) {
        let view = RegionTools(
            page: page, sizing: sizing, selection: selection,
            saved: display.map { SavedRegions(display: $0) }
        ) { [weak self] rect in self?.closeTools(rect) }
        let panel = NSHostingView(rootView: view)
        tools = panel
        panel.appearance = NSAppearance(named: .aqua)
        let size = panel.fittingSize
        panel.frame = CGRect(
            x: min(max(bar.frame.midX - size.width / 2, safeArea.minX), safeArea.maxX - size.width),
            y: min(bar.frame.minY, safeArea.maxY - size.height),
            width: size.width, height: size.height)
        // Return belongs to the text field until the editor is dismissed.
        confirm.keyEquivalent = ""
        bar.isHidden = true
        addSubview(panel)
        window?.invalidateCursorRects(for: self)
    }

    private func closeTools(_ rect: CGRect?) {
        tools?.removeFromSuperview()
        tools = nil
        confirm.keyEquivalent = "\r"
        if let rect {
            selection = rect
            ratioSource = nil
            aspect = .free
            ratioPicker.selectedSegment = 0
        }
        window?.makeFirstResponder(self)
        updateControls()
    }

    @objc private func changeAspect() {
        aspect = RegionAspect.allCases[ratioPicker.selectedSegment]
        // Switching between presets should not keep shrinking the original box.
        let box = ratioSource ?? selection
        ratioSource = box
        selection = CaptureRegion.centered(box, aspect: aspect, in: bounds)
        window?.makeFirstResponder(self)
        updateControls()
    }

    @objc private func resetSelection() {
        selection = .zero
        ratioSource = nil
        window?.makeFirstResponder(self)
        updateControls()
    }

    @objc private func cancelSelection() { onCancel?() }

    @objc private func confirmSelection() {
        guard drag == nil, !selection.isEmpty else { return }
        onSelect?(selection)
    }

    override func keyDown(with event: NSEvent) {
        if tools != nil {
            if event.keyCode == 53 { closeTools(nil) }
            return
        }
        if event.keyCode == 53 { return cancelSelection() }
        guard drag == nil else { return }
        if selection.isEmpty {
            if event.keyCode == 49 {
                let box = bounds.insetBy(dx: bounds.width / 4, dy: bounds.height / 4).integral
                ratioSource = box
                selection = CaptureRegion.centered(box, aspect: aspect, in: bounds)
                updateControls()
            }
            return
        }
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        let delta: CGSize
        switch event.keyCode {
        case 36, 76: return confirmSelection()
        case 51, 117: return resetSelection()
        case 123: delta = CGSize(width: -step, height: 0)
        case 124: delta = CGSize(width: step, height: 0)
        case 125: delta = CGSize(width: 0, height: step)
        case 126: delta = CGSize(width: 0, height: -step)
        default: return super.keyDown(with: event)
        }
        ratioSource = nil
        if event.modifierFlags.contains(.option) {
            let corner = CGPoint(x: selection.maxX, y: selection.maxY)
            selection = CaptureRegion.resized(
                selection, handle: corner, by: delta, in: bounds, aspect: aspect)
        } else {
            selection = CaptureRegion.moved(selection, by: delta, in: bounds)
        }
        updateControls()
    }

    private var dimensions: String {
        guard let size = sizing.output(for: selection) else { return localized("尺寸", "Size") }
        return "\(size.dimensions) px"
    }

    private func updateControls() {
        bar.isHidden = false
        sizeButton.title = dimensions
        for item in [reset, confirm] { item.isHidden = selection.isEmpty }
        if selection.isEmpty {
            let size = bar.fittingSize
            bar.frame = CGRect(
                x: safeArea.midX - size.width / 2, y: safeArea.minY + 42,
                width: size.width, height: size.height)
        } else {
            let size = bar.fittingSize
            let x = min(
                max(selection.midX - size.width / 2, safeArea.minX), safeArea.maxX - size.width)
            let below = selection.maxY + 12
            let above = selection.minY - 12 - size.height
            let y: CGFloat
            if below + size.height <= safeArea.maxY {
                y = below
            } else if above >= safeArea.minY {
                y = above
            } else {
                y = safeArea.maxY - size.height
            }
            bar.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let mask = NSBezierPath(rect: bounds)
        mask.appendRect(selection)
        mask.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.35).setFill()
        mask.fill()
        if !selection.isEmpty {
            let border = NSBezierPath(rect: selection)
            NSColor.black.withAlphaComponent(0.5).setStroke()
            border.lineWidth = 3
            border.stroke()
            NSColor.white.setStroke()
            border.lineWidth = 1.5
            border.stroke()
            if drag == nil {
                for handle in handles {
                    let rect = CGRect(origin: handle.center, size: .zero).insetBy(dx: -3, dy: -3)
                    let dot = NSBezierPath(ovalIn: rect)
                    NSColor.white.setFill()
                    dot.fill()
                    NSColor.controlAccentColor.setStroke()
                    dot.stroke()
                }
            }
        }

        let text: String
        if selection.isEmpty {
            text = localized(
                "拖动框选录制区域  ·  空格居中框选  ·  Esc 取消",
                "Drag to select  ·  Space centers a region  ·  Esc cancels")
        } else if drag != nil {
            text = dimensions
        } else {
            text = localized(
                "拖动边框调整  ·  方向键移动  ·  ⌥ 方向键缩放  ·  回车确认  ·  Esc 取消",
                "Drag edges to resize  ·  Arrows move  ·  ⌥ Arrows resize  ·  Return confirms  ·  Esc cancels"
            )
        }
        let label = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .medium),
                .foregroundColor: NSColor.white,
            ])
        let size = label.size()
        let origin = CGPoint(x: safeArea.midX - size.width / 2, y: safeArea.minY + 9)
        let badge = CGRect(origin: origin, size: size).insetBy(dx: -14, dy: -8)
        if !bar.isHidden && badge.intersects(bar.frame) { return }
        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: badge, xRadius: 12, yRadius: 12).fill()
        label.draw(at: origin)
    }
}
