import CoreGraphics
import Foundation

/// Screen-local points with a top-left origin, as used by SCStream.sourceRect.
struct CaptureRegion {
    static let minimumSide: CGFloat = 16

    static func rectangle(from start: CGPoint, to end: CGPoint, in bounds: CGRect) -> CGRect {
        CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y),
            width: abs(end.x - start.x), height: abs(end.y - start.y)
        ).intersection(bounds)
    }

    static func moved(_ rect: CGRect, by delta: CGSize, in bounds: CGRect) -> CGRect {
        CGRect(
            x: min(max(rect.minX + delta.width, bounds.minX), bounds.maxX - rect.width),
            y: min(max(rect.minY + delta.height, bounds.minY), bounds.maxY - rect.height),
            width: rect.width, height: rect.height)
    }

    /// Each handle sits on a corner or an edge midpoint. Only move the edges it touches.
    static func resized(
        _ rect: CGRect, handle: CGPoint, by delta: CGSize, in bounds: CGRect
    ) -> CGRect {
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
}
