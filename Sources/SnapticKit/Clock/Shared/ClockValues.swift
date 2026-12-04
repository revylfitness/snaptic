import Foundation

package protocol ClockOption: RawRepresentable, CaseIterable, Hashable, Codable, Sendable where RawValue == String {
    var title: String { get }
}
package enum ClockStyle: String, ClockOption {
    case overlapping, solid
    package var title: String { rawValue.capitalized }
}
package enum ClockColor: String, ClockOption {
    case multicolor, white, red, orange, yellow, green, mint, blue, purple, pink
    package var title: String { self == .multicolor ? "Pink & Purple" : rawValue.capitalized }
}
package enum ClockFont: String, ClockOption {
    case rounded, standard, condensed, expanded, serif
    package var title: String { rawValue.capitalized }
}
package enum ClockBackground: String, ClockOption {
    case black, tinted, clear
    package var title: String { rawValue.capitalized }
}
package enum ClockTimeFormat: String, ClockOption {
    case system, twelve, twentyFour
    package var title: String {
        switch self { case .system: return "System Setting"; case .twelve: return "12-Hour"; case .twentyFour: return "24-Hour" }
    }
}
package struct ClockLook: Codable, Equatable, Sendable {
    package var style: ClockStyle = .overlapping
    package var color: ClockColor = .multicolor
    package var font: ClockFont = .rounded
    package var background: ClockBackground = .black
    package var timeFormat: ClockTimeFormat = .system
    package var fillHeight = true
    package var tilt = true
    package var showDate = false
    package var nightMode = false
    package init() {}
}
package enum ClockEligibility: String, Codable, Sendable {
    case setup, off, disabled, desktopOnly = "desktop-only", paused, active
    package var message: String {
        switch self {
        case .setup: return "Set up Clock in Snaptic."
        case .off: return "Clock is off in Snaptic."
        case .disabled: return "Clock is disabled in Snaptic."
        case .desktopOnly: return "To use this widget, choose As a Widget or Both in Clock settings."
        case .paused: return "Clock is paused in Safe Mode."
        case .active: return "Clock is on."
        }
    }
}
package struct ClockRelayValue: Codable, Equatable, Sendable {
    package var version: Int
    package var generation: Int
    package var reason: ClockEligibility
    package init(generation: Int, reason: ClockEligibility) { self.version = 1; self.generation = generation; self.reason = reason }
    package static func decode(_ data: Data?) -> Self? {
        guard let data, data.count <= 1024, let v = try? JSONDecoder().decode(Self.self, from: data),
              v.version == 1, v.generation > 0 else { return nil }
        return v
    }
}
package enum ClockTime {
    package static let tilts = [-1.5, 2.5, -2.0, 3.0, -1.0]
    package static func night(_ date: Date, calendar: Calendar) -> Bool {
        let h = calendar.component(.hour, from: date); return h >= 22 || h < 6
    }
    package static func minuteDates(_ now: Date, calendar: Calendar) -> [Date] {
        let first = calendar.dateInterval(of: .minute, for: now)?.start ?? now
        return (0..<240).map { first.addingTimeInterval(Double($0) * 60) }
    }
}

package struct ClockIdentity: Equatable, Sendable {
    package let domain: String, kind: String, scheme: String
    package init?(bundleID: String?) {
        switch bundleID {
        case "app.snaptic.Snaptic", "app.snaptic.Snaptic.ClockWidget":
            domain = "app.snaptic.Snaptic.ClockWidgetState"; kind = "SnapticClock"; scheme = "snaptic-clock"
        case "org.snapticqa.ClockPreview", "org.snapticqa.ClockPreview.ClockWidget":
            domain = "org.snapticqa.ClockPreview.ClockWidgetState"; kind = "SnapticClockPreview"; scheme = "snaptic-clock-preview"
        default: return nil
        }
    }
    package func accepts(_ url: URL) -> Bool { url.absoluteString == scheme + "://settings/widget" }
}
