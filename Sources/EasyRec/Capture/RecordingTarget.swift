import AppKit
import ScreenCaptureKit

extension RecorderModel {
    var targetName: String {
        guard let filter else { return "" }
        let fallback =
            filter.style == .display
            ? localized("所选屏幕", "Selected screen") : localized("所选窗口", "Selected window")
        guard #available(macOS 15.2, *) else { return fallback }
        if filter.style == .display {
            let name = filter.selectedScreen?.localizedName ?? fallback
            return region == nil ? name : localized("区域 · \(name)", "Region · \(name)")
        }
        guard let window = filter.includedWindows.first else { return fallback }
        let app = window.owningApplication?.applicationName ?? ""
        let title = window.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if title.isEmpty { return app.isEmpty ? fallback : app }
        return app.isEmpty || app == title ? title : "\(app) · \(title)"
    }

    var targetPixelSize: CaptureGeometry? {
        guard let filter else { return nil }
        let rect = region ?? filter.contentRect
        return try? CaptureGeometry.fit(
            width: rect.width, height: rect.height, scale: Double(filter.pointPixelScale),
            maxEdge: Double(preferences.quality.rawValue))
    }
}

extension SCContentFilter {
    @available(macOS 15.2, *)
    @MainActor var selectedScreen: NSScreen? {
        guard let display = includedDisplays.first else { return nil }
        return NSScreen.screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
                .uint32Value == display.displayID
        }
    }
}
