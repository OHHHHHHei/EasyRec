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
        memory.enabled = false
        memory = RememberedRegions(defaults: defaults)
        precondition(!memory.enabled)
        memory.save(forward, for: "A")
        memory.enabled = true
        precondition(memory.region(for: "A", in: bounds.size) == nil)
        precondition(memory.region(for: "B", in: bounds.size) == nil)
        print("PASS: Per-display region memory, changed bounds, disabling and clearing")
    }
}
