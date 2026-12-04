import Foundation

package enum ClockPageControls: ControlTable {
    package static let surface = "clock.page"
    package static let controls: [ControlSpec] = [
        ControlSpec("clock.page.useClock", .setting, keys: ["modules.*.enabled"], search: SearchSpec("Use Clock", keywords: ["BigClock", "enable"], root: "clock")),
        ControlSpec("clock.page.widget", .button, search: SearchSpec("Widget settings", keywords: ["enable widget", "desktop", "both"], root: "clock")),
        ControlSpec("clock.page.placement", .setting, keys: ["layout", "anchor", "width"], search: SearchSpec("Desktop placement", keywords: ["move", "position", "size", "display"], root: "clock")),
        ControlSpec("clock.page.sharing", .setting, keys: ["sharing"], search: SearchSpec("Sharing & Recording", keywords: ["presentation", "hide", "private", "meeting"], root: "clock")),
        ControlSpec("clock.page.look", .setting, keys: ["look"], search: SearchSpec("Desktop appearance", keywords: ["style", "color", "time format", "date", "night", "font"], root: "clock")),
        ControlSpec("clock.page.restore", .button, search: SearchSpec("Restore Clock defaults", keywords: ["reset"], root: "clock")),
    ]
}
