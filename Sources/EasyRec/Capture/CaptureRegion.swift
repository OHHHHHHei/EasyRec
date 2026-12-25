import CoreGraphics
import Foundation

enum RegionAspect: String, CaseIterable {
    case free
    case widescreen = "16:9"
    case classic = "4:3"
    case square = "1:1"
    case portrait = "9:16"

    var ratio: CGFloat? {
        switch self {
        case .free: nil
        case .widescreen: 16 / 9
        case .classic: 4 / 3
        case .square: 1
        case .portrait: 9 / 16
        }
    }
}

/// Screen-local points with a top-left origin, as used by SCStream.sourceRect.
struct CaptureRegion {
    static let minimumSide: CGFloat = 16

    static func rectangle(
        from start: CGPoint, to end: CGPoint, in bounds: CGRect, aspect: RegionAspect = .free
    ) -> CGRect {
        let box = CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y),
            width: abs(end.x - start.x), height: abs(end.y - start.y)
        ).intersection(bounds)
        guard let ratio = aspect.ratio, !box.isEmpty else { return box }
        let height = min(box.width / ratio, box.height)
        let width = height * ratio
        return CGRect(
            x: start.x < end.x ? box.minX : box.maxX - width,
            y: start.y < end.y ? box.minY : box.maxY - height, width: width, height: height)
    }

    static func centered(_ rect: CGRect, aspect: RegionAspect, in bounds: CGRect) -> CGRect {
        guard let ratio = aspect.ratio, !rect.isEmpty else { return rect }
        let height = max(minimumSide, minimumSide / ratio, min(rect.width / ratio, rect.height))
        let size = CGSize(width: height * ratio, height: height)
        let crop = CGRect(
            x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
            width: size.width, height: size.height)
        return moved(crop, by: .zero, in: bounds)
    }

    static func moved(_ rect: CGRect, by delta: CGSize, in bounds: CGRect) -> CGRect {
        CGRect(
            x: min(max(rect.minX + delta.width, bounds.minX), bounds.maxX - rect.width),
            y: min(max(rect.minY + delta.height, bounds.minY), bounds.maxY - rect.height),
            width: rect.width, height: rect.height)
    }

    /// Each handle sits on a corner or an edge midpoint. Only move the edges it touches.
    static func resized(
        _ rect: CGRect, handle: CGPoint, by delta: CGSize, in bounds: CGRect,
        aspect: RegionAspect = .free
    ) -> CGRect {
        if let ratio = aspect.ratio {
            return resizedLocked(rect, handle: handle, by: delta, in: bounds, ratio: ratio)
        }
        var left = rect.minX
        var right = rect.maxX
        var top = rect.minY
        var bottom = rect.maxY
        if handle.x == left {
            left = min(max(left + delta.width, bounds.minX), right - minimumSide)
        } else if handle.x == right {
            right = max(min(right + delta.width, bounds.maxX), left + minimumSide)
        }
        if handle.y == top {
            top = min(max(top + delta.height, bounds.minY), bottom - minimumSide)
        } else if handle.y == bottom {
            bottom = max(min(bottom + delta.height, bounds.maxY), top + minimumSide)
        }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Keep the opposite corner or edge midpoint anchored. Express both drag axes in points of height.
    private static func resizedLocked(
        _ rect: CGRect, handle: CGPoint, by delta: CGSize, in bounds: CGRect, ratio: CGFloat
    ) -> CGRect {
        let dx = handle.x == rect.minX ? -delta.width : handle.x == rect.maxX ? delta.width : 0
        let dy = handle.y == rect.minY ? -delta.height : handle.y == rect.maxY ? delta.height : 0
        let change = abs(dx / ratio) > abs(dy) ? dx / ratio : dy
        let maxWidth: CGFloat
        if handle.x == rect.minX {
            maxWidth = rect.maxX - bounds.minX
        } else if handle.x == rect.maxX {
            maxWidth = bounds.maxX - rect.minX
        } else {
            maxWidth = 2 * min(rect.midX - bounds.minX, bounds.maxX - rect.midX)
        }
        let maxHeight: CGFloat
        if handle.y == rect.minY {
            maxHeight = rect.maxY - bounds.minY
        } else if handle.y == rect.maxY {
            maxHeight = bounds.maxY - rect.minY
        } else {
            maxHeight = 2 * min(rect.midY - bounds.minY, bounds.maxY - rect.midY)
        }
        let height = min(
            maxHeight, maxWidth / ratio,
            max(minimumSide, minimumSide / ratio, rect.height + change))
        let width = height * ratio
        let x =
            handle.x == rect.minX
            ? rect.maxX - width
            : handle.x == rect.maxX ? rect.minX : rect.midX - width / 2
        let y =
            handle.y == rect.minY
            ? rect.maxY - height
            : handle.y == rect.maxY ? rect.minY : rect.midY - height / 2
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
