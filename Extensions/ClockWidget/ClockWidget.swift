import AppIntents
import CoreFoundation
import SwiftUI
import WidgetKit

private struct Entry: TimelineEntry {
    let date: Date, look: ClockLook, state: ClockEligibility
    var sample = false
}
private struct Provider: AppIntentTimelineProvider {
    private func eligibility() -> ClockEligibility {
        guard let id = ClockIdentity(bundleID: Bundle.main.bundleIdentifier),
              CFPreferencesSynchronize(id.domain as CFString,kCFPreferencesCurrentUser,kCFPreferencesAnyHost) else { return .setup }
        return ClockRelayValue.decode(CFPreferencesCopyValue("eligibility" as CFString,id.domain as CFString,
            kCFPreferencesCurrentUser,kCFPreferencesAnyHost) as? Data)?.reason ?? .setup
    }
    func placeholder(in context: Context) -> Entry { Entry(date: .now,look: ClockLook(),state: .active,sample: true) }
    func snapshot(for configuration: SnapticClockAppearance, in context: Context) async -> Entry {
        Entry(date:.now,look:configuration.look,state:context.isPreview ? .active : eligibility(),sample:context.isPreview)
    }
    func timeline(for configuration: SnapticClockAppearance, in context: Context) async -> Timeline<Entry> {
        let now = Date(), state = eligibility(), look = configuration.look
        guard state == .active else { return Timeline(entries:[Entry(date:now,look:look,state:state)],policy:.after(now.addingTimeInterval(900))) }
        return Timeline(entries:ClockTime.minuteDates(now,calendar:.current).map { Entry(date:$0,look:look,state:state) },policy:.atEnd)
    }
}
private struct WidgetFace: View {
    let entry: Entry
    @Environment(\.widgetFamily) var family
    var body: some View {
        let face = ClockFace(date: entry.date,look:entry.look,stacked:family == .systemLarge)
        Group {
            if entry.state == .active {
                face.overlay(alignment:.bottomTrailing) {
                    if entry.sample { Text("Sample").font(.caption2).padding(8) }
                }.containerBackground(for:.widget) { face.backgroundView }
            } else {
                VStack(spacing:8) { Image(systemName:"clock"); Text(entry.state.message); Text("Clock Settings").font(.caption) }
                    .multilineTextAlignment(.center).padding().containerBackground(for:.widget) { Color.gray.opacity(0.15) }
            }
        }.widgetURL(ClockIdentity(bundleID:Bundle.main.bundleIdentifier).flatMap { URL(string:$0.scheme + "://settings/widget") })
    }
}
@main struct SnapticClockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind:ClockIdentity(bundleID:Bundle.main.bundleIdentifier)?.kind ?? "UnconfiguredClock",
            intent:SnapticClockAppearance.self,provider:Provider()) { entry in WidgetFace(entry:entry) }
            .configurationDisplayName("Snaptic Clock").description("A desktop clock with its own style and colors.")
            .supportedFamilies([.systemMedium,.systemLarge,.systemExtraLarge]).contentMarginsDisabled()
    }
}
