import SwiftUI
#if !CLOCK_WIDGET
import SnapticKit
#endif

// BigClock’s original glyphs, spacing, palette and fitting, shared by both surfaces.
fileprivate extension ClockColor {
    // Hue, saturation, brightness of the main color.
    private var hsb: (Double, Double, Double) {
        switch self {
        case .multicolor: return (0.71, 0.42, 1.00)
        case .white: return (0, 0, 0.96)
        case .red: return (0.01, 0.80, 1.00)
        case .orange: return (0.09, 0.95, 1.00)
        case .yellow: return (0.14, 0.95, 1.00)
        case .green: return (0.37, 0.75, 0.85)
        case .mint: return (0.49, 0.55, 0.92)
        case .blue: return (0.58, 0.95, 1.00)
        case .purple: return (0.77, 0.62, 0.95)
        case .pink: return (0.93, 0.75, 1.00)
        }
    }

    var color: Color {
        let (h, s, b) = hsb
        return Color(hue: h, saturation: s, brightness: b)
    }

    /// One shade per numeral for the overlapping style.
    var shades: [Color] {
        switch self {
        case .multicolor:
            return [
                Color(hue: 0.90, saturation: 0.48, brightness: 0.83),
                Color(hue: 0.71, saturation: 0.42, brightness: 1.00),
                Color(hue: 0.80, saturation: 0.70, brightness: 0.65),
                Color(hue: 0.93, saturation: 0.60, brightness: 0.95),
            ]
        case .white:
            return [Color(white: 0.97), Color(white: 0.78), Color(white: 0.88), Color(white: 0.70)]
        default:
            let (h, s, b) = hsb
            func wrap(_ value: Double) -> Double { value < 0 ? value + 1 : (value > 1 ? value - 1 : value) }
            return [
                Color(hue: h, saturation: s, brightness: b),
                Color(hue: wrap(h + 0.03), saturation: s * 0.70, brightness: min(1, b * 1.05)),
                Color(hue: wrap(h - 0.03), saturation: s, brightness: b * 0.78),
                Color(hue: h, saturation: s * 0.55, brightness: b),
            ]
        }
    }
}

fileprivate extension ClockFont {
    func font(size: CGFloat) -> Font {
        switch self {
        case .rounded: return .system(size: size, weight: .black, design: .rounded)
        case .standard: return .system(size: size, weight: .heavy)
        case .condensed: return .system(size: size, weight: .heavy)
        case .expanded: return .system(size: size, weight: .heavy)
        case .serif: return .system(size: size, weight: .bold, design: .serif)
        }
    }

    var width: Font.Width {
        switch self {
        case .condensed: return .condensed
        case .expanded: return .expanded
        default: return .standard
        }
    }
}

struct ClockFace: View {
    let date: Date
    let look: ClockLook
    let stacked: Bool
    @Environment(\.timeZone) private var zone
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar

    private var isNight: Bool {
        guard look.nightMode else { return false }
        var cal = calendar; cal.timeZone = zone
        return ClockTime.night(date, calendar: cal)
    }

    private var tint: Color {
        isNight ? Color(red: 0.85, green: 0.10, blue: 0.08) : look.color.color
    }

    private var shades: [Color] {
        if isNight {
            return [
                Color(red: 0.85, green: 0.10, blue: 0.08),
                Color(red: 0.65, green: 0.08, blue: 0.06),
                Color(red: 0.95, green: 0.20, blue: 0.14),
                Color(red: 0.55, green: 0.06, blue: 0.05),
            ]
        }
        return look.color.shades
    }

    private var hourString: String {
        switch look.timeFormat {
        case .system:
            return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: zone).hour(.defaultDigits(amPM: .omitted)))
        case .twelve:
            return formatted("h")
        case .twentyFour:
            return formatted("HH")
        }
    }

    private var minuteString: String { formatted("mm") }

    private func formatted(_ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    var body: some View {
        VStack(spacing: 0) {
            if look.showDate {
                Text(date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .textCase(.uppercase)
                    .foregroundStyle(tint.opacity(0.7))
                    .padding(.top, 12)
            }
            if stacked {
                // Square widget: stack hours over minutes.
                VStack(spacing: 0) {
                    line(hourString, shadeOffset: 0)
                    line(minuteString, shadeOffset: hourString.count)
                }
            } else {
                line("\(hourString):\(minuteString)", shadeOffset: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: look.showDate ? .dateTime.weekday().month().day().hour().minute() : .dateTime.hour().minute()))
    }

    // MARK: Fitting

    // Picks the largest font size whose content fits the width, and reports how
    // much to stretch the numerals vertically so they fill the widget's height
    // the way the StandBy clock fills the screen.
    private func line(_ string: String, shadeOffset: Int) -> some View {
        GeometryReader { geo in
            let maxWidth = geo.size.width * 0.92
            let targetCapHeight = geo.size.height * 0.74
            let largest = geo.size.height * 1.3
            let sizes = Array(stride(from: largest, to: 12, by: -max(2, largest * 0.025)))
            ViewThatFits(in: .horizontal) {
                ForEach(sizes, id: \.self) { size in
                    // Digit height is roughly 70% of the font size.
                    let stretch = look.fillHeight ? min(1.7, max(1, targetCapHeight / (size * 0.70))) : 1
                    Group {
                        switch look.style {
                        case .solid:
                            solidLine(string, size: size, stretch: stretch)
                        case .overlapping:
                            overlappingLine(string, size: size, stretch: stretch, shadeOffset: shadeOffset)
                        }
                    }
                    .fixedSize()
                }
            }
            .frame(width: maxWidth, height: geo.size.height)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }

    // MARK: Solid style

    private func solidLine(_ string: String, size: CGFloat, stretch: CGFloat) -> some View {
        Text(string)
            .font(look.font.font(size: size))
            .fontWidth(look.font.width)
            .monospacedDigit()
            .lineLimit(1)
            .scaleEffect(x: 1, y: stretch)
            .foregroundStyle(
                LinearGradient(
                    colors: [tint, tint.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .widgetAccentable()
    }

    // MARK: Overlapping style


    // Each numeral gets its own shade and overlaps its neighbours; where they
    // cross, the colors lighten. The colon is two translucent dots on top.
    private func overlappingLine(_ string: String, size: CGFloat, stretch: CGFloat, shadeOffset: Int) -> some View {
        let characters = Array(string)
        return HStack(spacing: -size * 0.115) {
            ForEach(Array(characters.enumerated()), id: \.offset) { index, character in
                if character == ":" {
                    VStack(spacing: size * 0.14 * stretch) {
                        Circle()
                        Circle()
                    }
                    .frame(width: size * 0.21)
                    .foregroundStyle(Color(white: 0.75).opacity(0.75))
                    .zIndex(1)
                } else {
                    let digitIndex = shadeOffset + index - (characters[..<index].contains(":") ? 1 : 0)
                    Text(String(character))
                        .font(look.font.font(size: size))
                        .fontWidth(look.font.width)
                        .lineLimit(1)
                        .scaleEffect(x: 1, y: stretch)
                        .rotationEffect(.degrees(look.tilt ? ClockTime.tilts[digitIndex % ClockTime.tilts.count] : 0))
                        .foregroundStyle(shades[digitIndex % shades.count])
                        .blendMode(.screen)
                }
            }
        }
        .compositingGroup()
    }

    // MARK: Background

    @ViewBuilder
    var backgroundView: some View {
        if isNight {
            Color.black
        } else {
            switch look.background {
            case .black:
                Color.black
            case .tinted:
                ZStack {
                    Color.black
                    LinearGradient(
                        colors: [tint.opacity(0.30), tint.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            case .clear:
                Color.clear
            }
        }
    }
}
