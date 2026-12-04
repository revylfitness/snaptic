import Foundation

package struct ClockRect: Equatable {
    package let x: Double, y: Double, width: Double, height: Double
    package init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
    var minX: Double { x }
    var minY: Double { y }
    var maxX: Double { x + width }
    var maxY: Double { y + height }
    func insetBy(dx: Double, dy: Double) -> Self {
        Self(x: x + dx, y: y + dy, width: max(0, width - 2*dx), height: max(0, height - 2*dy))
    }
}

package enum ClockMode: String, ClockOption {
    case desktop, widget, both
    package var title: String {
        switch self { case .desktop: return "On the Desktop"; case .widget: return "As a Widget"; case .both: return "Both" }
    }
    package var hasDesktop: Bool { self != .widget }
    package var hasWidget: Bool { self != .desktop }
}
package enum ClockLayout: String, ClockOption {
    case wide, stacked, auto
    package var title: String { rawValue.capitalized }
    package func stacked(on screen: ClockRect) -> Bool { self == .stacked || (self == .auto && screen.height > screen.width) }
}
package enum ClockAnchor: String, ClockOption {
    case topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight
    package var title: String {
        switch self { case .topLeft: return "Top Left"; case .topRight: return "Top Right"; case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"; default: return rawValue.capitalized }
    }
    var unit: ClockCenter {
        let i = Self.allCases.firstIndex(of: self) ?? 0
        return ClockCenter(x: Double(i % 3) / 2, y: Double(2 - i / 3) / 2)
    }
}
package enum ClockSharing: String, ClockOption {
    case normal, hideAll
    package var title: String { self == .normal ? "Show Normally" : "Hide All" }
}

/// Presentation is local to this Mac. A monitor-specific preview preference is never permission to show on main.
package struct ClockPresentationPolicy: Encodable {
    private let version = 2
    package var sharing: ClockSharing
    package init(_ sharing: ClockSharing) { self.sharing = sharing }
    private struct Stored: Decodable {
        let version: Int, sharing: String
        let allowed: Set<String>?, salt: Data?
    }
    package static func decode(_ data: Data?) -> Self? {
        guard let data, data.count < 16384, let p = try? JSONDecoder().decode(Stored.self, from: data) else { return nil }
        switch p.version {
        case 1:
            guard p.salt?.count == 32, let allowed = p.allowed, allowed.count <= 64,
                  allowed.allSatisfy({ $0.count == 64 && $0.allSatisfy { "0123456789abcdef".contains($0) } }) else { return nil }
            if p.sharing == "privateOnly" { return Self(.hideAll) }
        case 2: guard p.allowed == nil, p.salt == nil else { return nil }
        default: return nil
        }
        return ClockSharing(rawValue: p.sharing).map(Self.init)
    }
}
package struct ClockCenter: Codable, Equatable, Sendable {
    package var x: Double, y: Double
    package init(x: Double, y: Double) { self.x = min(1,max(0,x)); self.y = min(1,max(0,y)) }
}
package struct ClockConfig: ConfigModel {
    package static let key = "SnapticClockV1"
    package static let exportedKeys = ["mode","look","width","opacity","layout","anchor"]
    // Nil means damaged/unknown; never treat unreadable admission fields as a grant.
    package var mode: ClockMode? = .desktop
    package var mainDisplayApproved = true
    package var look = ClockLook()
    package var width = 0.30, opacity = 1.0
    package var layout: ClockLayout = .wide
    package var anchor: ClockAnchor = .topLeft
    package var center: ClockCenter?
    /// A saved drag has no selected preset, so even the previous preset can be selected again.
    package var positionPreset: ClockAnchor? {
        get { center == nil ? anchor : nil }
        set { if let newValue { anchor = newValue; center = nil } }
    }
    package init() {}
    private enum CodingKeys: String, CodingKey { case mode, mainDisplayApproved, look, width, opacity, layout, anchor, center }
    private enum LegacyKeys: String, CodingKey { case target }
    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try? c.decode(ClockMode.self, forKey: .mode)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        let oldTarget = try? legacy.decode(String.self, forKey: .target)
        let permitted = oldTarget == "main" || oldTarget == "all"
        mainDisplayApproved = c.contains(.mainDisplayApproved) ?
            c.lossy(.mainDisplayApproved, false) && (!legacy.contains(.target) || permitted) : permitted
        look = c.lossy(.look, ClockLook()); width = c.lossy(.width, 0.30); opacity = c.lossy(.opacity, 1.0)
        layout = c.lossy(.layout, .wide); anchor = c.lossy(.anchor, .topLeft)
        center = try? c.decode(ClockCenter.self, forKey: .center)
    }
    package func sanitized() -> Self {
        var v = self
        v.width = width.isFinite ? min(0.80,max(0.10,width)) : 0.30
        v.opacity = opacity.isFinite ? min(1,max(0.40,opacity)) : 1
        if let center { v.center = ClockCenter(x: center.x, y: center.y) }
        return v
    }
    package static func eligibility(master: Bool?, mode: ClockMode?, killed: Bool, safeMode: Bool) -> ClockEligibility {
        if killed { return .disabled }; guard let master else { return .setup }; if !master { return .off }
        guard let mode else { return .setup }; if safeMode { return .paused }; return mode.hasWidget ? .active : .desktopOnly
    }
    package func allowsDesktop(on display: UInt32, main: UInt32, sharing: ClockSharing) -> Bool {
        mainDisplayApproved && sharing == .normal && main != 0 && display == main
    }
    package func frame(visible: ClockRect, screen: ClockRect) -> ClockRect {
        let inset = min(16, max(0,min(visible.width,visible.height)/2))
        let area = visible.insetBy(dx:inset,dy:inset)
        let ratio: Double = layout.stacked(on:screen) ? 1 : 2
        let w = max(0,min(visible.width * width, area.width, area.height * ratio)), h = w/ratio
        let a = anchor.unit
        let x = center.map { visible.minX + $0.x*visible.width-w/2 } ?? (area.minX + (area.width-w)*a.x)
        let y = center.map { visible.minY + $0.y*visible.height-h/2 } ?? (area.minY + (area.height-h)*a.y)
        return ClockRect(x:min(area.maxX-w,max(area.minX,x)), y:min(area.maxY-h,max(area.minY,y)),width:w,height:h)
    }
}
