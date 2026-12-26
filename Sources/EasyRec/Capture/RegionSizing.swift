import Foundation

/// Size inputs are output pixels. The overlay and SCStream sourceRect use display points.
struct RegionSizing {
    let bounds: CGRect
    let scale: Double
    let maxEdge: Int

    var minimum: Int { Int(ceil(CaptureRegion.minimumSide * scale / 2)) * 2 }
    var maximum: CaptureGeometry {
        func limit(_ points: CGFloat) -> Int { min(maxEdge, Int(points * scale)) / 2 * 2 }
        return CaptureGeometry(width: limit(bounds.width), height: limit(bounds.height))
    }

    func output(for rect: CGRect) -> CaptureGeometry? {
        try? CaptureGeometry.fit(
            width: rect.width, height: rect.height, scale: scale, maxEdge: Double(maxEdge))
    }

    // A capped output size can describe a larger source area. Applying the
    // prefilled dimensions should not reinterpret them as a new crop.
    func editedRegion(_ pixels: CaptureGeometry, around selection: CGRect) -> CGRect? {
        if !selection.isEmpty, pixels == output(for: selection) { return selection }
        return region(pixels, around: selection)
    }

    func region(_ pixels: CaptureGeometry, around selection: CGRect) -> CGRect? {
        guard pixels.width.isMultiple(of: 2), pixels.height.isMultiple(of: 2),
            pixels.width >= minimum, pixels.height >= minimum,
            pixels.width <= maximum.width, pixels.height <= maximum.height
        else { return nil }
        let center = selection.isEmpty ? bounds : selection
        // Avoid losing two output pixels if a fractional display scale rounds down.
        func points(_ value: Int) -> Double {
            let side = Double(value) / scale
            return side * scale < Double(value) ? side.nextUp : side
        }
        let size = CGSize(width: points(pixels.width), height: points(pixels.height))
        let rect = CGRect(
            x: center.midX - size.width / 2, y: center.midY - size.height / 2,
            width: size.width, height: size.height)
        return CaptureRegion.moved(rect, by: .zero, in: bounds)
    }

    var presets: [CaptureGeometry] {
        [
            (1920, 1080), (1280, 720), (1080, 1920), (1080, 1080), (1024, 768), (720, 1280),
            (640, 480), (3840, 2160),
        ]
        .map { CaptureGeometry(width: $0.0, height: $0.1) }
        .filter { region($0, around: .zero) != nil }
    }
}

extension CaptureGeometry {
    var dimensions: String { "\(width) × \(height)" }
}
