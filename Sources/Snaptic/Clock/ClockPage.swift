import AppKit
import SwiftUI
import SnapticKit

struct ClockPage: View, ControlDeclaring {
    typealias Controls = ClockPageControls
    @ObservedObject var module: ClockModule
    @State private var chosen: CGDirectDisplayID?
    @FocusState private var widgetFocus: Bool
    @ObservedObject private var highlight = SettingsHighlight.shared
    private var c: ClockConfig { module.config.value }
    private var selected: ClockDesktop.Display? {
        module.desktop.displays.first { $0.id == chosen } ?? module.desktop.displays.first(where: \.main) ?? module.desktop.displays.first
    }
    private func field<T>(_ key: WritableKeyPath<ClockConfig, T>) -> Binding<T> {
        Binding(get: { c[keyPath: key] }, set: { v in module.edit { $0[keyPath: key] = v } })
    }
    private func look<T>(_ key: WritableKeyPath<ClockLook, T>) -> Binding<T> {
        Binding(get: { c.look[keyPath: key] }, set: { v in module.edit { $0.look[keyPath: key] = v } })
    }
    private func picker<T: ClockOption>(_ title: String, _ binding: Binding<T>) -> some View where T.AllCases: RandomAccessCollection {
        Picker(title, selection: binding) { ForEach(T.allCases, id: \.self) { v in Text(v.title).tag(v) } }
    }
    var body: some View {
        SettingsPageScaffold(route: SettingsRoute("clock")) {
            SettingsPageHeader(module.title, summary: module.summary, symbol: module.symbolName, tint: module.tint,
                               isOn: Binding(get: { module.persistence.grant.master == true && !module.killed },
                                             set: { _ = module.change(master: $0, mode: nil) }),
                               switchLabel: L("Use Clock"), status: module.statusText, control: ControlID("clock.page.useClock"))
                .disabled(module.killed || module.safe || module.persistence.holding)
            Section {
                if let error = module.persistence.error { Text(error).foregroundStyle(.secondary) }
                if module.persistence.holding && !module.killed && !module.safe {
                    Button(L("Repair Clock and Leave It Off")) { _ = module.change(master: false, mode: .desktop, repair: true) }
                }
                if module.killed {
                    Text(DefaultsLock.details(domain: ConfigStore<ClockConfig>.persistentDomainName, key: ModuleHost.disableKey(.clock)))
                } else if module.safe {
                    Text(L("Leave Safe Mode and reopen Snaptic to enable Clock."))
                } else if !module.persistence.holding {
                    if module.persistence.grant.master == true {
                        picker(L("Show Clock"), Binding(get: { c.mode ?? .desktop }, set: { _ = module.change(master: nil, mode: $0) }))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("As a Widget")).font(.headline).accessibilityAddTraits(.isHeader).focusable().focused($widgetFocus)
                        if module.persistence.reason == .active {
                            Text(L("Widget enabled. macOS may still be updating it."))
                            Text(L("Control-click the desktop, choose Edit Widgets, then add Snaptic Clock. Use Edit Widget on each clock to choose its appearance."))
                        } else {
                            Text(module.persistence.grant.master == true ? L("Enable the widget alongside your desktop clock.") : L("Enable Clock in widget-only mode. Your desktop appearance and position will be kept."))
                            Button(L("Enable Widget")) {
                                guard module.host?.settingsWindow.allowsWidgetAction == true else { return }
                                module.enableWidget()
                            }
                        }
                    }.modifier(SettingsAnchor(ControlID("clock.page.widget")))
                        .onChange(of: highlight.token) { _, _ in
                            if highlight.anchor == "clock.page.widget" { widgetFocus = true }
                        }
                }
                if !module.killed && !module.safe && (module.persistence.grant.master != true || c.mode == .widget) {
                    sharingControls
                    Text(L("Sharing settings affect desktop clocks. Placed widgets remain visible.")).foregroundStyle(.secondary)
                }
            } header: { Text(L("Clock surfaces")) }
            if module.persistence.grant.master == true && !module.killed && !module.safe && !module.persistence.holding {
                if c.mode?.hasDesktop == true { desktopSection }
                Section {
                    let face = ClockFace(date: .now, look: c.look, stacked: c.layout == .stacked)
                    LabeledContent(L("Desktop preview")) {
                        face.background { face.backgroundView }.frame(width: 164, height: c.layout == .stacked ? 150 : 82)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    picker(L("Style"), look(\.style)); picker(L("Color"), look(\.color)); picker(L("Font"), look(\.font))
                    picker(L("Background"), look(\.background)); picker(L("Time Format"), look(\.timeFormat))
                    Toggle(L("Stretch numerals to fill height"), isOn: look(\.fillHeight))
                    Toggle(L("Tilt overlapping numerals"), isOn: look(\.tilt)).disabled(c.look.style != .overlapping)
                    Toggle(L("Show date"), isOn: look(\.showDate)); Toggle(L("Red at night (10 PM–6 AM)"), isOn: look(\.nightMode))
                } header: { Text(L("Desktop appearance")) }
                .modifier(SettingsAnchor(ControlID("clock.page.look")))
                PageFooterButtons(advanced: nil, help: SettingsRoute("clock"),
                                  restoreDefaults: RestoreDefaults(scopeName: L("Clock"), destructive: false, action: module.restoreLook),
                                  restoreControl: ControlID("clock.page.restore"))
            }
        }
    }
    @ViewBuilder private var sharingControls: some View {
            picker(L("Sharing & Recording"), Binding(get: { module.persistence.policy.sharing }, set: { module.sharing($0) }))
                .modifier(SettingsAnchor(ControlID("clock.page.sharing")))
            if module.persistence.policy.sharing == .privateOnly {
                ForEach(module.desktop.displays) { d in
                    if let key = d.privateKey {
                        Toggle(d.screen.localizedName, isOn: Binding(get: { module.persistence.policy.allowed.contains(key) }, set: { on in
                            var a = module.persistence.policy.allowed; if on { a.insert(key) } else { a.remove(key) }
                            module.sharing(.privateOnly, allow: a)
                        }))
                    } else { Text(d.screen.localizedName + L(" · Cannot verify this as a private display.")).foregroundStyle(.secondary) }
                }
            }
    }
    private var desktopSection: some View {
        Section {
            Picker(L("Show on"), selection: Binding<ClockTarget?>(get: { c.target }, set: { choice in module.edit { $0.target = choice } })) {
                if c.target == nil { Text(L("Choose a Display")).tag(nil as ClockTarget?) }
                ForEach(ClockTarget.allCases, id: \.self) { t in Text(t.title).tag(Optional(t)) }
            }
            if c.target == .selected {
                ForEach(module.desktop.displays) { d in
                    if let key = d.original {
                        Toggle(d.screen.localizedName, isOn: Binding(get: { c.selected.contains(key) }, set: { on in
                            module.edit { if on { $0.selected.insert(key) } else { $0.selected.remove(key) } }
                        }))
                    } else { Text(d.screen.localizedName + L(" · Display needs identification")).foregroundStyle(.secondary) }
                }
                if module.desktop.missingOriginals {
                    Button(L("Use Main Display for Now")) { module.desktop.useMain() }.disabled(!module.desktop.canSubstitute)
                }
            }
            picker(L("Default layout"), field(\.layout))
            if !module.desktop.displays.isEmpty {
                Picker(L("Adjust display"), selection: Binding(get: { module.desktop.moving ?? selected?.id }, set: {
                    chosen = $0
                    if let id = $0, module.desktop.moving != nil { module.desktop.selectForMove(id) }
                })) {
                    ForEach(module.desktop.displays) { d in Text(d.screen.localizedName).tag(Optional(d.id)) }
                }
            }
            if let key = selected?.placement {
                Picker(L("Layout on this display"), selection: Binding<ClockLayout?>(get: { c.positions[key]?.layout }, set: { value in
                    module.edit { $0.positions[key, default: ClockPosition()].layout = value }
                })) {
                    Text(L("Use Default")).tag(nil as ClockLayout?)
                    ForEach(ClockLayout.allCases, id: \.self) { v in Text(v.title).tag(Optional(v)) }
                }
                picker(L("Position on this display"), Binding(get: { c.positions[key]?.anchor ?? c.anchor }, set: { v in
                    module.edit { $0.positions[key, default: ClockPosition()].anchor = v; $0.positions[key]?.center = nil }
                }))
                Button(L("Apply This Position to All Displays")) {
                    let anchor = c.positions[key]?.anchor ?? c.anchor
                    module.edit { v in v.anchor = anchor; for k in Array(v.positions.keys) { v.positions[k]?.anchor = nil; v.positions[k]?.center = nil } }
                }
            }
            HStack { Text(L("Size")); Spacer()
                ForEach([20, 30, 45], id: \.self) { n in Button(n == 20 ? L("Small") : n == 30 ? L("Medium") : L("Large")) { module.edit { $0.width = Double(n)/100 } } }
            }
            SliderSetting(L("Custom width"), value: field(\.width), in: 0.10...0.80, step: 0.01, defaultValue: 0.30, format: .percent(of: 1), commit: .onRelease)
            SliderSetting(L("Opacity"), value: field(\.opacity), in: 0.40...1.0, step: 0.05, defaultValue: 1, format: .percent(of: 1), commit: .onRelease)
            if module.desktop.moving == nil {
                Button(L("Move Clock…")) { module.desktop.beginMove(selected?.id) }
                    .disabled(!module.desktop.visibleIDs.contains(selected?.id ?? 0))
            } else {
                HStack {
                    ForEach(["←", "→", "↓", "↑"], id: \.self) { direction in
                        Button(direction) {
                            let n: CGFloat = NSEvent.modifierFlags.contains(.shift) ? 10 : 1
                            module.desktop.nudge(direction == "←" ? -n : direction == "→" ? n : 0, direction == "↓" ? -n : direction == "↑" ? n : 0)
                        }.accessibilityLabel([ "←": L("Move left"), "→": L("Move right"), "↓": L("Move down"), "↑": L("Move up") ][direction] ?? direction)
                    }
                    Spacer(); Button(L("Cancel")) { module.desktop.endMove(false) }; Button(L("Done")) { module.desktop.endMove(true) }
                }
            }
            sharingControls
        } header: { Text(L("Desktop placement")) } footer: {
            Text(L("Choose Hide All before sharing or changing displays. A clock on an allowed display is visible to anyone viewing that display. These controls do not hide a placed widget."))
        }.modifier(SettingsAnchor(ControlID("clock.page.placement")))
    }
}
