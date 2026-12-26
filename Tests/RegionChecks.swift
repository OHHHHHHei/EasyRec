import CoreGraphics
import Foundation

@main
struct RegionChecks {
    static func main() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let forward = CaptureRegion.rectangle(
            from: CGPoint(x: 40, y: 80),
            to: CGPoint(x: 400, y: 300), in: bounds)
        let reverse = CaptureRegion.rectangle(
            from: CGPoint(x: 400, y: 300),
            to: CGPoint(x: 40, y: 80), in: bounds)
        precondition(forward == reverse && forward == CGRect(x: 40, y: 80, width: 360, height: 220))
        let clipped = CaptureRegion.rectangle(
            from: CGPoint(x: -10, y: 850),
            to: CGPoint(x: 1600, y: 1000), in: bounds)
        precondition(clipped == CGRect(x: 0, y: 850, width: 1440, height: 50))
        let moved = CaptureRegion.moved(forward, by: CGSize(width: -100, height: 900), in: bounds)
        precondition(moved == CGRect(x: 0, y: 680, width: 360, height: 220))
        let nudged = CaptureRegion.moved(moved, by: CGSize(width: 1, height: -10), in: bounds)
        precondition(nudged == CGRect(x: 1, y: 670, width: 360, height: 220))

        let expanded = CaptureRegion.resized(
            forward, handle: CGPoint(x: forward.maxX, y: forward.minY),
            by: CGSize(width: 2000, height: -150), in: bounds)
        precondition(expanded == CGRect(x: 40, y: 0, width: 1400, height: 300))
        let right = CaptureRegion.resized(
            forward, handle: CGPoint(x: forward.maxX, y: forward.midY),
            by: CGSize(width: 50, height: 200), in: bounds)
        precondition(right == CGRect(x: 40, y: 80, width: 410, height: 220))
        let smallest = CaptureRegion.resized(
            forward, handle: CGPoint(x: forward.minX, y: forward.maxY),
            by: CGSize(width: 500, height: -400), in: bounds)
        precondition(smallest == CGRect(x: 384, y: 80, width: 16, height: 16))
        print("PASS: Region drawing, movement, resizing, minimum size and screen boundaries")

        for aspect in RegionAspect.allCases where aspect != .free {
            let ratio = aspect.ratio!
            func check(_ rect: CGRect) {
                precondition(bounds.insetBy(dx: -0.001, dy: -0.001).contains(rect))
                precondition(abs(rect.width / rect.height - ratio) < 0.0001)
                precondition(min(rect.width, rect.height) >= CaptureRegion.minimumSide - 0.001)
            }
            let origin = CGPoint(x: 660, y: 500)
            for end in [CGPoint(x: -10, y: -5), CGPoint(x: 2000, y: 1000)] {
                let rect = CaptureRegion.rectangle(
                    from: origin, to: end, in: bounds, aspect: aspect)
                check(rect)
                precondition(rect.minX == origin.x || rect.maxX == origin.x)
                precondition(rect.minY == origin.y || rect.maxY == origin.y)
            }
            let r = CaptureRegion.centered(forward, aspect: aspect, in: bounds)
            check(r)
            precondition(r.midX == forward.midX && r.midY == forward.midY)
            check(CaptureRegion.centered(smallest, aspect: aspect, in: bounds))
            for x in [r.minX, r.midX, r.maxX] {
                for y in [r.minY, r.midY, r.maxY] where x != r.midX || y != r.midY {
                    let handle = CGPoint(x: x, y: y)
                    for step: CGFloat in [-2000, -1, 1, 2000] {
                        let changed = CaptureRegion.resized(
                            r, handle: handle, by: CGSize(width: step, height: step),
                            in: bounds, aspect: aspect)
                        check(changed)
                        let fixedX =
                            x == r.minX ? changed.maxX : x == r.maxX ? changed.minX : changed.midX
                        let fixedY =
                            y == r.minY ? changed.maxY : y == r.maxY ? changed.minY : changed.midY
                        precondition(abs(fixedX - (2 * r.midX - x)) < 0.001)
                        precondition(abs(fixedY - (2 * r.midY - y)) < 0.001)
                    }
                }
            }
        }
        print("PASS: Four locked aspect ratios, centered crop and eight resize handles")

        let retina = RegionSizing(bounds: bounds, scale: 2, maxEdge: 1920)
        let fullHD = CaptureGeometry(width: 1920, height: 1080)
        let centered = retina.region(fullHD, around: .zero)!
        precondition(centered == CGRect(x: 240, y: 180, width: 960, height: 540))
        precondition(retina.output(for: centered) == fullHD)
        precondition(retina.region(fullHD, around: clipped)?.minY == 360)
        precondition(retina.region(fullHD, around: forward)?.minX == 0)
        precondition(retina.maximum == CaptureGeometry(width: 1920, height: 1800))
        for invalid in [(1919, 1080), (1920, 1079), (1922, 1080), (1280, 1802), (30, 32)] {
            let size = CaptureGeometry(width: invalid.0, height: invalid.1)
            precondition(retina.region(size, around: forward) == nil)
        }
        let compact = RegionSizing(bounds: bounds, scale: 2, maxEdge: 1280)
        precondition(compact.region(fullHD, around: .zero) == nil)
        let hd = CaptureGeometry(width: 1280, height: 720)
        precondition(compact.output(for: centered) == hd)
        for cap in [1280, 1920, 3840] {
            let sizing = RegionSizing(bounds: bounds, scale: 2, maxEdge: cap)
            let displayed = sizing.output(for: centered)!
            precondition(sizing.editedRegion(displayed, around: centered) == centered)
        }
        let smaller = CGRect(x: 400, y: 270, width: 640, height: 360)
        precondition(compact.region(hd, around: centered) == smaller)
        precondition(compact.editedRegion(hd, around: .zero) == smaller)
        precondition(retina.editedRegion(hd, around: centered) == smaller)
        precondition(compact.editedRegion(fullHD, around: centered) == nil)
        print("PASS: Unchanged dimensions keep the crop while explicit presets and edits resize it")
        let standard = RegionSizing(bounds: bounds, scale: 1, maxEdge: 3840)
        precondition(!standard.presets.contains(fullHD) && retina.presets.contains(fullHD))
        let fractional = RegionSizing(bounds: bounds, scale: Double(Float(1.2)), maxEdge: 1920)
        for sizing in [retina, compact, standard, fractional] {
            for pixels in sizing.presets {
                let rect = sizing.region(pixels, around: clipped)!
                precondition(bounds.contains(rect) && sizing.output(for: rect) == pixels)
            }
        }
        print("PASS: Precise output pixels, center retention, Retina, display and quality limits")

        let name = "EasyRec.RegionTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        var memory = RememberedRegions(defaults: defaults)
        precondition(memory.enabled && memory.region(for: "A", in: bounds.size) == nil)
        memory.save(forward, for: "A")
        memory.save(moved, for: "B")
        memory = RememberedRegions(defaults: defaults)
        precondition(memory.region(for: "A", in: bounds.size) == forward)
        precondition(memory.region(for: "B", in: bounds.size) == moved)
        precondition(memory.region(for: "B", in: CGSize(width: 800, height: 600)) == nil)
        memory.save(nudged, for: "A")
        precondition(memory.region(for: "A", in: bounds.size) == nudged)
        var favorites = SavedRegions(display: "A", defaults: defaults)
        favorites.save(forward, as: " Demo ")
        favorites.save(moved, as: "demo")
        favorites.save(moved, as: "  ")
        favorites.save(centered, as: "教程")
        memory.enabled = false
        memory = RememberedRegions(defaults: defaults)
        precondition(!memory.enabled)
        memory.save(forward, for: "A")
        memory.enabled = true
        precondition(memory.region(for: "A", in: bounds.size) == nil)
        precondition(memory.region(for: "B", in: bounds.size) == nil)
        print("PASS: Per-display region memory, changed bounds, disabling and clearing")

        favorites = SavedRegions(display: "A", defaults: defaults)
        precondition(favorites.items.map(\.name) == ["教程", "Demo"])
        precondition(favorites.items.map(\.rect) == [centered, forward])
        precondition(SavedRegions(display: "B", defaults: defaults).items.isEmpty)
        favorites.remove(favorites.items[0])
        precondition(SavedRegions(display: "A", defaults: defaults).items.map(\.rect) == [forward])
        print("PASS: Named regions persist per display independently of automatic memory")
    }
}
