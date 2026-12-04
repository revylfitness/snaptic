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
package enum ClockTarget: String, ClockOption {
    case main, all, selected
    package var title: String {
        switch self { case .main: return "Main Display"; case .all: return "All Displays"; case .selected: return "Selected Displays" }
    }
}
package enum ClockSharing: String, ClockOption {
    case normal, privateOnly, hideAll
    package var title: String {
        switch self { case .normal: return "Show Normally"; case .privateOnly: return "Only on Private Displays"; case .hideAll: return "Hide All" }
    }
}
package struct ClockCenter: Codable, Equatable, Sendable {
    package var x: Double, y: Double
    package init(x: Double, y: Double) { self.x = min(1,max(0,x)); self.y = min(1,max(0,y)) }
}
package struct ClockPosition: Codable, Equatable, Sendable {
    package var anchor: ClockAnchor?
    package var center: ClockCenter?
    package var layout: ClockLayout?
    package init() {}
}
/// One Move session. Only Done applies its edits; a temporary main display never enters the saved layout.
package struct ClockMoveDraft {
    package private(set) var positions: [String: ClockCenter] = [:]
    package private(set) var temporary: ClockCenter?
    package init() {}
    package mutating func stage(_ center: ClockCenter, key: String?, isTemporary: Bool) {
        if isTemporary { temporary = center }
        else if let key { positions[key] = center }
    }
    package func apply(to config: inout ClockConfig) {
        for (key, center) in positions { config.positions[key, default: ClockPosition()].center = center }
    }
}
package struct ClockConfig: ConfigModel {
    package static let key = "SnapticClockV1"
    package static let exportedKeys = ["mode","look","width","opacity","layout","anchor"]
    // Nil means damaged/unknown; never treat unreadable admission fields as a grant.
    package var mode: ClockMode? = .desktop
    package var target: ClockTarget? = .main
    package var look = ClockLook()
    package var width = 0.30, opacity = 1.0
    package var layout: ClockLayout = .wide
    package var anchor: ClockAnchor = .topLeft
    package var selected: Set<String> = []
    package var positions: [String: ClockPosition] = [:]
    package init() {}
    private enum CodingKeys: String, CodingKey { case mode, target, look, width, opacity, layout, anchor, selected, positions }
    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try? c.decode(ClockMode.self, forKey: .mode); target = try? c.decode(ClockTarget.self, forKey: .target)
        look = c.lossy(.look, ClockLook()); width = c.lossy(.width, 0.30); opacity = c.lossy(.opacity, 1.0)
        layout = c.lossy(.layout, .wide); anchor = c.lossy(.anchor, .topLeft)
        selected = c.lossy(.selected, []); positions = c.lossy(.positions, [:])
    }
    package func sanitized() -> Self {
        var v = self
        v.width = width.isFinite ? min(0.80,max(0.10,width)) : 0.30
        v.opacity = opacity.isFinite ? min(1,max(0.40,opacity)) : 1
        func valid(_ key: String) -> Bool { key.count == 64 && key.allSatisfy { "0123456789abcdef".contains($0) } }
        v.selected = Set(selected.filter(valid).sorted().prefix(64))
        v.positions = Dictionary(uniqueKeysWithValues: positions.keys.filter(valid).sorted().prefix(64).compactMap { k in
            guard var p = positions[k] else { return nil }
            if let c = p.center { p.center = ClockCenter(x:c.x,y:c.y) }
            return (k,p)
        })
        return v
    }
    package static func eligibility(master: Bool?, mode: ClockMode?, killed: Bool, safeMode: Bool) -> ClockEligibility {
        if killed { return .disabled }; guard let master else { return .setup }; if !master { return .off }
        guard let mode else { return .setup }; if safeMode { return .paused }; return mode.hasWidget ? .active : .desktopOnly
    }
    package func frame(visible: ClockRect, screen: ClockRect, position: ClockPosition?) -> ClockRect {
        let inset = min(16, max(0,min(visible.width,visible.height)/2))
        let area = visible.insetBy(dx:inset,dy:inset)
        let ratio: Double = (position?.layout ?? layout).stacked(on:screen) ? 1 : 2
        let w = max(0,min(visible.width * width, area.width, area.height * ratio)), h = w/ratio
        let a = (position?.anchor ?? anchor).unit, center = position?.center
        let x = center.map { visible.minX + $0.x*visible.width-w/2 } ?? (area.minX + (area.width-w)*a.x)
        let y = center.map { visible.minY + $0.y*visible.height-h/2 } ?? (area.minY + (area.height-h)*a.y)
        return ClockRect(x:min(area.maxX-w,max(area.minX,x)), y:min(area.maxY-h,max(area.minY,y)),width:w,height:h)
    }
}
