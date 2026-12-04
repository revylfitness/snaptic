import AppIntents
#if !CLOCK_WIDGET
import SnapticKit
#endif

// Finite string menus persist across both supported WidgetKit hosts. Each widget owns its intent.
private protocol ClockMenu: DynamicOptionsProvider { associatedtype Choice: ClockOption }
private extension ClockMenu {
    func results() async throws -> [String] { Choice.allCases.map(\.title) }
}
private struct StyleOptions: ClockMenu { typealias Choice = ClockStyle }
private struct ColorOptions: ClockMenu { typealias Choice = ClockColor }
private struct FontOptions: ClockMenu { typealias Choice = ClockFont }
private struct BackgroundOptions: ClockMenu { typealias Choice = ClockBackground }
private struct FormatOptions: ClockMenu { typealias Choice = ClockTimeFormat }

struct SnapticClockAppearance: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Clock Appearance"
    static let description = IntentDescription("Choose how this clock looks.")
    @Parameter(title: "Style", default: "Overlapping", optionsProvider: StyleOptions()) var style: String
    @Parameter(title: "Color", default: "Pink & Purple", optionsProvider: ColorOptions()) var color: String
    @Parameter(title: "Font", default: "Rounded", optionsProvider: FontOptions()) var font: String
    @Parameter(title: "Background", default: "Black", optionsProvider: BackgroundOptions()) var background: String
    @Parameter(title: "Time Format", default: "System Setting", optionsProvider: FormatOptions()) var format: String
    @Parameter(title: "Stretch Numerals to Fill Height", default: true) var fillHeight: Bool
    @Parameter(title: "Tilt Numerals (Overlapping Style)", default: true) var tilt: Bool
    @Parameter(title: "Show Date", default: false) var showDate: Bool
    @Parameter(title: "Red at Night (10 PM – 6 AM)", default: false) var nightMode: Bool
    var look: ClockLook {
        var v = ClockLook()
        v.style = ClockStyle.allCases.first { $0.title == style } ?? v.style
        v.color = ClockColor.allCases.first { $0.title == color } ?? v.color
        v.font = ClockFont.allCases.first { $0.title == font } ?? v.font
        v.background = ClockBackground.allCases.first { $0.title == background } ?? v.background
        v.timeFormat = ClockTimeFormat.allCases.first { $0.title == format } ?? v.timeFormat
        v.fillHeight = fillHeight; v.tilt = tilt; v.showDate = showDate; v.nightMode = nightMode
        return v
    }
}
