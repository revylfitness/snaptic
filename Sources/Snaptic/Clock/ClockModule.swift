import AppKit
import SwiftUI
import SnapticKit

@MainActor final class ClockModule: NSObject, ObservableObject, SnapticModule {
    let id: ModuleID = .clock
    let title = L("Clock"), symbolName = "clock", summary = L("Show a clock on your desktop, as a widget, or both.")
    var tint: SettingsTint { .purple }
    var requiredPermissions: Set<Permission> { [] }
    private(set) var state: ModuleState = .stopped
    let config: ConfigStore<ClockConfig>
    let persistence: ClockPersistence
    let desktop = ClockDesktop()
    private(set) weak var host: ModuleHost?
    private var context: ModuleContext?
    private var rawObservers: [DefaultsKeyObserver] = []
    private var seenConfig: ClockConfig?
    private var closed = false
    init(config: ConfigStore<ClockConfig>, persistence: ClockPersistence) {
        self.config = config; self.persistence = persistence
        super.init(); desktop.module = self
    }
    func attach(_ host: ModuleHost) { self.host = host }
    var killed: Bool { host?.disabledByDefaults.contains(.clock) != false }
    var safe: Bool { host?.safeMode.isActive != false }
    var desktopEnabled: Bool {
        !killed && !safe && !persistence.holding && persistence.grant.master == true &&
        persistence.grant.mode?.hasDesktop == true && config.value.target != nil
    }
    var desktopReason: String {
        if killed { return "disabled" }; if persistence.holding { return "recovery" }
        if persistence.grant.master != true { return "off" }; if safe { return "paused" }
        if persistence.grant.mode?.hasDesktop != true { return "widget-only" }
        if config.value.target == nil { return "select-display" }
        if persistence.policy.sharing == .hideAll { return "hiddenForPresentation" }
        if desktop.count > 0 { return "visible" }
        return persistence.policy.sharing == .privateOnly ? "no-private-display" : "waiting"
    }
    var statusText: String {
        switch desktopReason {
        case "disabled": return L("Clock was disabled in Snaptic’s launch settings.")
        case "recovery": return L("Clock’s settings need repair before it can show the time.")
        case "off": return L("Clock is off.")
        case "paused": return L("Clock is paused in Safe Mode.")
        case "widget-only": return L("Only widgets are enabled.")
        case "select-display": return L("Choose a desktop display to resume Clock.")
        case "hiddenForPresentation": return L("All desktop clocks are hidden.")
        case "no-private-display": return L("No selected display is allowed for private use.")
        case "visible": return L("Desktop clocks visible: ") + String(desktop.count)
        default: return L("Waiting for an eligible display or an unlocked desktop.")
        }
    }
    func bootstrap() {
        persistence.launch(killed: killed, safe: safe); seenConfig = config.value
        for key in [ModuleHost.modulesKey, ClockConfig.key] {
            let masterKey = key == ModuleHost.modulesKey
            if let watcher = DefaultsKeyObserver(key: key, changedValue: { [weak self] raw in
                let bytes = raw as? Data
                // Carry invalid bytes through the queue; a quick delete/restore must not erase the deletion.
                let invalid = masterKey ? ClockGrant.master(in: bytes) == nil :
                    bytes.flatMap { $0.count <= 4*1024*1024 ? try? JSONDecoder().decode(ClockConfig.self, from: $0) : nil }?.mode == nil
                DispatchQueue.main.async { self?.outside(invalid: invalid) }
            }) { rawObservers.append(watcher) }
        }
        if let policyObserver = DefaultsKeyObserver(key: ClockPersistence.policyKey, changedValue: { [weak self] raw in
            let invalid = ClockPersistence.decodePolicy(raw as? Data) == nil
            DispatchQueue.main.async {
                guard let self, !self.closed else { return }
                self.desktop.retire(); self.persistence.readPresentation(invalid: invalid); self.refresh(); self.changed()
            }
        }) { rawObservers.append(policyObserver) }
        for n in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(timeChanged), name: n, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(timeChanged), name: NSWorkspace.didWakeNotification, object: nil)
    }
    private func outside(invalid: Bool) {
        guard !closed else { return }
        if invalid { desktop.retire(); persistence.hold(); changed(); return }
        let previous = persistence.grant, reason = persistence.reason
        persistence.reconcile()
        if previous != persistence.grant || reason != persistence.reason || seenConfig != config.value {
            desktop.clearTemporary(); seenConfig = config.value; refresh(); changed()
        }
    }
    @objc private func timeChanged() {
        if persistence.reason == .active { persistence.requestRefresh() }
        desktop.refreshTime()
    }
    func changed() { objectWillChange.send(); context?.requestMenuRebuild() }
    func shutdown() {
        closed = true
        // Finishing the current transaction keeps a committed widget active across an ordinary quit.
        persistence.reconcile(); persistence.finishRefresh()
        rawObservers.removeAll(); NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self); desktop.stop()
    }
    func start(_ context: ModuleContext) {
        self.context = context
        state = safe ? .degraded(L("Paused in Safe Mode")) : .running
        register(context); refresh()
    }
    func stop() { desktop.stop(); self.context = nil; state = .stopped; changed() }
    private func refresh() {
        guard !closed, context != nil, desktopEnabled else { desktop.stop(); return }
        desktop.start(); desktop.render()
    }
    @discardableResult func change(master: Bool?, mode: ClockMode?, repair: Bool = false) -> Bool {
        guard let host, !killed, !safe || (master == false && mode == nil) else { return false }
        var m = host.modulesStore.value, c = config.value
        if let master { m.setEnabled(master, for: .clock) }
        if let mode { c.mode = mode }
        if repair { m.setEnabled(false, for: .clock); c.mode = .desktop; if c.target == nil { c.target = .main } }
        desktop.retire(); desktop.clearTemporary()
        let ok = persistence.commit(modules: m, config: c, explicitRepair: repair)
        seenConfig = config.value; refresh(); changed()
        return ok
    }
    func enableWidget() {
        persistence.reconcile()
        guard !safe, !killed, !persistence.holding else { return }
        if persistence.grant.master == false { _ = change(master: true, mode: .widget) }
        else if persistence.grant.mode == .desktop { _ = change(master: true, mode: .both) }
    }
    func edit(_ mutate: (inout ClockConfig) -> Void) {
        guard let host, !killed, !safe, !persistence.holding else { return }
        var c = config.value; mutate(&c); c = c.sanitized()
        if c.target != config.value.target || c.selected != config.value.selected { desktop.clearTemporary() }
        desktop.retire(); _ = persistence.commit(modules: host.modulesStore.value, config: c)
        seenConfig = config.value; refresh(); changed()
    }
    func sharing(_ sharing: ClockSharing, allow: Set<String>? = nil) {
        desktop.retire()
        var p = persistence.policy; p.sharing = sharing
        if let allow { p.allowed = allow }
        _ = persistence.remember(p); refresh(); changed()
    }
    func restoreLook() {
        edit { c in let defaults = ClockConfig(); c.look = defaults.look; c.width = defaults.width; c.opacity = defaults.opacity
            c.anchor = defaults.anchor; c.layout = defaults.layout; c.positions = [:] }
    }
    @discardableResult func applyBackup(modules m: ModulesConfig, config c: ClockConfig) -> Bool {
        desktop.retire(); desktop.clearTemporary()
        guard !(killed || safe) || ClockGrant(master: m.isEnabled(.clock), mode: c.mode).onlyRevokes(persistence.grant) else { refresh(); return false }
        let ok = persistence.commit(modules: m, config: c); seenConfig = config.value; refresh(); changed(); return ok
    }
    @discardableResult func resetAll() -> Bool {
        guard let host else { return false }
        desktop.retire(); desktop.clearTemporary()
        let restrictive = persistence.policy.sharing != .normal || persistence.holding
        var m = ModulesConfig(); m.setEnabled(false, for: .clock)
        guard persistence.remember(.initial(restrictive ? .hideAll : .normal)),
              persistence.commit(modules: m, config: ClockConfig(), explicitRepair: true) else { changed(); return false }
        host.modulesStore.flush(); changed(); return true
    }
    private func register(_ ctx: ModuleContext) {
        ctx.commands.register("clock status", policy: .read, offOnly: false, cliAllowed: true,
                              summary: L("Clock status: clock status [--json]"), lifetime: ctx.lifetime) { [weak self] r, _ in
            guard let self, self.persistence.grant.master == true, !self.killed else { return .failure(ControlExit.usage, L("Unknown command.")) }
            guard r.arguments.isEmpty || r.arguments == ["--json"] else { return .failure(ControlExit.usage, "clock status [--json]") }
            let data: [String: Any] = ["mode": self.config.value.mode?.rawValue ?? "unknown",
                                       "desktopState": self.desktopReason, "desktopWindowCount": self.desktop.count,
                                       "moveActive": self.desktop.moving != nil, "widgetEligibility": self.persistence.reason.rawValue]
            if r.json || !r.arguments.isEmpty, let bytes = try? JSONSerialization.data(withJSONObject: data, options: .sortedKeys) {
                return .ok(String(decoding: bytes, as: UTF8.self))
            }
            return .ok(self.diagnosticsLines().joined(separator: "\n"))
        }
        ctx.commands.register("clock show", policy: .low, offOnly: false, cliAllowed: true,
                              summary: L("Choose where Clock appears: clock show desktop|widget|both"), lifetime: ctx.lifetime) { [weak self] r, _ in
            guard let self, self.persistence.grant.master == true, !self.killed else { return .failure(ControlExit.usage, L("Unknown command.")) }
            guard r.arguments.count == 1, let mode = ClockMode(rawValue: r.arguments[0]) else { return .failure(ControlExit.usage, "clock show desktop|widget|both") }
            guard self.change(master: nil, mode: mode) else { return .failure(ControlExit.refused, self.persistence.error ?? self.statusText) }
            return .ok(mode.title)
        }
    }
    func diagnosticsLines() -> [String] {
        ["Mode: " + (config.value.mode?.rawValue ?? "unknown"), "Desktop: " + desktopReason + " (" + String(desktop.count) + ")",
         "Widget eligibility: " + persistence.reason.rawValue]
    }
    func settingsRoot() -> SettingsRoot {
        SettingsRoot(id: id.rawValue, title: title, symbol: symbolName, tint: tint) { [weak self] in
            guard let self else { return AnyView(EmptyView()) }; return AnyView(ClockPage(module: self))
        }
    }
    func settingsIndex() -> [SettingsSearchEntry] { SettingsIndex.entries([ClockPageControls.self], root: id.rawValue) }
    func menuSection() -> [NSMenuItem] {
        var items = ClockMode.allCases.map { mode in
            MenuKit.toggle(mode.title, isOn: mode == config.value.mode, enabled: !safe) { [weak self] in _ = self?.change(master: nil, mode: mode) }
        }
        items.append(MenuKit.separator())
        if desktop.moving != nil {
            items.append(MenuKit.action(L("Done Moving Clock")) { [weak self] in self?.desktop.endMove(true) })
        } else {
            items.append(MenuKit.action(L("Move Clock…"), enabled: desktop.count > 0) { [weak self] in self?.desktop.beginMove() })
        }
        items.append(MenuKit.submenu(L("Sharing & Recording"), ClockSharing.allCases.map { p in
            MenuKit.toggle(p.title, isOn: persistence.policy.sharing == p) { [weak self] in self?.sharing(p) }
        }))
        items.append(MenuKit.action(L("Clock Settings…")) { [weak self] in self?.host?.openSettings(page: SettingsRootID.clock) })
        return items
    }
}
