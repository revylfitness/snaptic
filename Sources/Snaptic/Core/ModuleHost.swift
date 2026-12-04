import AppKit
import Combine
import SnapticKit

/// Owns the modules, their config stores and the host services they share (PLAN §3.3).
/// - one ConfigStore per key for the app's lifetime (`SnapticModulesV1`, `SnapticDisplaysV1`, the three Awake
///   stores and the migration ledger `SnapticMigrationsV1`; the switcher keeps `SnapticConfig.v1` through
///   AppSettings);
/// - runs the one-time migrations in a fixed order before any module starts (0.3 R5-2);
/// - starts and stops modules per ModulesConfig, collapsing toggle storms (300 ms);
/// - one permission request per launch, through PermissionFlow;
/// - stops modules in reverse start order and flushes every store on quit.
@MainActor final class ModuleHost: ObservableObject {
    static let modulesKey = "SnapticModulesV1"
    static let displaysKey = "SnapticDisplaysV1"
    static let didLaunchBeforeKey = "SnapticDidLaunchBefore"
    static let awakeKey = AwakeConfig.key
    static let awakeStateKey = AwakeRuntimeSnapshot.key
    static let awakeHistoryKey = "SnapticAwakeHistoryV1"
    static let ledgerKey = MigrationLedger.key
    static let iconsKey = IconsConfig.key
    static let iconsAppsKey = IconsAppsState.key
    static let dockKey = DockConfig.key
    /// 0.3.1 E1a: `CFBundleVersion`, written at every launch so later versions can tell an upgrade apart. Navigation
    /// state: not backed up and not cleared by Reset.
    static let lastRunVersionKey = "SnapticLastRunVersion"
    /// `Modules.disable.<id>` (N14): a module with this key set to true in Snaptic's persistent domain never starts.
    static func disableKey(_ id: ModuleID) -> String { KillSwitches.key(prefix: "Modules", id: id.rawValue) }
    /// Collapses quick on/off/on toggles into one transition.
    static let applyDelay: TimeInterval = 0.3

    let safeMode: SafeModeState
    let modulesStore: ConfigStore<ModulesConfig>
    let displaysStore: ConfigStore<DisplaysConfig>
    let awakeStore: ConfigStore<AwakeConfig>
    let awakeStateStore: ConfigStore<AwakeRuntimeSnapshot>
    let awakeHistoryStore: ConfigStore<AwakeHistory>
    let ledgerStore: ConfigStore<MigrationLedger>
    let iconsStore: ConfigStore<IconsConfig>
    let iconsAppsStore: ConfigStore<IconsAppsState>
    /// 0.5 H10 (A6a): Dock Previews' settings, `SnapticDockV1`.
    let dockStore: ConfigStore<DockConfig>
    let switcherSettings = AppSettings.shared
    let signals = HostSignals()
    /// Modules turned off by `Modules.disable.<id>`, read once at launch (N14).
    let disabledByDefaults: Set<ModuleID>

    let hotkeys = GlobalHotkeys()
    let commands = ControlCommandRegistry()
    let otherApps = OtherAppsMonitor()
    let toasts: ToastPresenter
    let permissions: PermissionFlow
    let spawner: HelperSpawner
    let relauncher: Relauncher

    let switcher: WindowSwitcherModule
    let displays: DisplaysModule
    let awake: AwakeModule
    let icons: IconsModule
    /// 0.5 H1, A6a: the real module, still drawing nothing until A3, A4a and A5.
    let clock: ClockModule
    let clockStore: ConfigStore<ClockConfig>
    let dock: DockPreviewsModule

    /// 0.3.1 B3.4: sleep left off by an earlier lid-closed session (host level: whatever Awake's state, also in Safe
    /// Mode). StatusMenu and IndicatorController draw its rows; T-lid-app fills it in.
    let lidRecovery = LidRecoveryState()
    /// 0.3.1 E4: Sparkle's updater, nil when this build doesn't carry Sparkle (ad hoc, from source) or before
    /// `startUpdater()`. Nothing else calls into Sparkle.
    var updater: (any UpdaterControlling)? { updaterController }
    /// The same updater, for the pages that observe it (About, onboarding, the 0.3.1 card).
    private(set) var updaterController: UpdaterController?
    /// Fires on main whenever `updater?.availableUpdate` or `hasPendingQuitInstall` changes. It exists before the
    /// updater starts, so StatusMenu subscribes once at init (as it does for `lidRecovery.objectWillChange`) and only
    /// marks menus dirty. T-update sends it; T-menu listens.
    let updaterChanged = PassthroughSubject<Void, Never>()

    /// This is the first launch ever (no earlier Snaptic ran for this user).
    let isFirstLaunch: Bool
    /// 0.3.1 E1a: this launch is an upgrader's first 0.3.1 launch (Settings opens on the welcome card).
    let isFirstV031Launch: Bool

    /// Bumped whenever modules start or stop or their pages change (Settings refresh).
    @Published private(set) var revision = 0

    private let lifetime = Lifetime()
    private var running: [ModuleID: Lifetime] = [:]
    private var applyWork: DispatchWorkItem?
    private var applying = false
    private var launchPermissionsRequested = false
    private var sinks: [AnyCancellable] = []
    private var isShutDown = false
    /// The rules M1 made and the displays they name, while its one-time toast is due (§4.6, C7).
    private var m1Toast: (ruleIDs: Set<StableID>, displayNames: [String])?
    private var m1ToastSink: AnyCancellable?

    private(set) lazy var statusMenu = StatusMenu(host: self)
    private(set) lazy var settingsWindow = SettingsWindowHost(host: self)
    private(set) lazy var onboarding = Onboarding(host: self)
    private(set) lazy var controlServer = ControlServer(registry: commands)

    init(safeMode: SafeModeState, toasts: ToastPresenter, permissions: PermissionFlow, spawner: HelperSpawner,
         relauncher: Relauncher) {
        self.safeMode = safeMode
        self.toasts = toasts
        self.permissions = permissions
        self.spawner = spawner
        self.relauncher = relauncher

        // Upgrade rule (PLAN §3.4), decided before the store fills in defaults.
        let modulesExisted = ConfigStore<ModulesConfig>.persistentData(forKey: Self.modulesKey) != nil
        let domain = UserDefaults.standard.persistentDomain(forName: ConfigStore<ModulesConfig>.persistentDomainName)
        let launchedBefore = (domain?[Self.didLaunchBeforeKey] as? Bool) == true
        isFirstLaunch = !launchedBefore

        let clockState = ClockPersistence(prior: domain, fresh: !launchedBefore && !modulesExisted)
        let store = ConfigStore<ModulesConfig>(key: Self.modulesKey)
        if !modulesExisted {
            // A fresh value equals init(), so nothing would be pending: force the write, or
            // a new user who quits at Welcome counts as an upgrader next launch (W1).
            store.value = ModulesConfig.firstRun(launchedBefore: launchedBefore)
            store.save(force: true)
        }
        modulesStore = store
        UserDefaults.standard.set(true, forKey: Self.didLaunchBeforeKey)

        let displaysConfig = ConfigStore<DisplaysConfig>(key: Self.displaysKey)
        displaysStore = displaysConfig
        let awakeConfig = ConfigStore<AwakeConfig>(key: Self.awakeKey)
        let awakeState = ConfigStore<AwakeRuntimeSnapshot>(key: Self.awakeStateKey)
        let awakeHistory = ConfigStore<AwakeHistory>(key: Self.awakeHistoryKey)
        let ledger = ConfigStore<MigrationLedger>(key: Self.ledgerKey)
        let iconsConfig = ConfigStore<IconsConfig>(key: Self.iconsKey)
        let iconsApps = ConfigStore<IconsAppsState>(key: Self.iconsAppsKey)
        let dockConfig = ConfigStore<DockConfig>(key: Self.dockKey)
        let clockConfig = ConfigStore<ClockConfig>(key: ClockConfig.key)
        clockState.initializeIfNeeded(modules: store, config: clockConfig)
        clockStore = clockConfig
        clock = ClockModule(config: clockConfig, persistence: clockState)
        let disabled = KillSwitches.read(domain, prefix: "Modules", as: ModuleID.self)
        let v031Upgrader = MigrationLedger.isV031Upgrader(modulesExisted: modulesExisted, launchedBefore: launchedBefore)
        let firstV031 = !ledger.value.has(.v031Welcome) && v031Upgrader
        let m1 = Self.runMigrations(modules: store, modulesExisted: modulesExisted, v031Upgrader: v031Upgrader,
                                    displays: displaysConfig, awake: awakeConfig, icons: iconsConfig,
                                    iconsApps: iconsApps, dock: dockConfig, ledger: ledger, toasts: toasts)
        isFirstV031Launch = firstV031
        if let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
            UserDefaults.standard.set(build, forKey: Self.lastRunVersionKey)
        }
        if disabled.contains(.awake) {
            // N14: nothing restores; a snapshot left from earlier is cleared at launch, after its sessions are
            // recorded in History (review5 awake F1).
            HistoryController.recordDiscardedSnapshot(awakeState, history: awakeHistory, config: awakeConfig.value)
            awakeHistory.flush()
            awakeState.value = AwakeRuntimeSnapshot()
            awakeState.flush()
        }
        awakeStore = awakeConfig
        awakeStateStore = awakeState
        awakeHistoryStore = awakeHistory
        ledgerStore = ledger
        iconsStore = iconsConfig
        iconsAppsStore = iconsApps
        dockStore = dockConfig
        disabledByDefaults = disabled
        switcher = WindowSwitcherModule()
        displays = DisplaysModule(config: displaysConfig)
        awake = AwakeModule(config: awakeConfig, state: awakeState, history: awakeHistory)
        icons = IconsModule(config: iconsConfig, apps: iconsApps)
        dock = DockPreviewsModule(config: dockConfig)
        m1Toast = Self.pendingM1Toast(m1, ledger: ledger, awake: awakeConfig)
        // H9 (P-24): Snaptic doesn't activate over the Window Switcher panel.
        let signals = self.signals
        ActivationPolicyController.shared.switcherPanelOpen = { [weak signals] in signals?.switcherVisible ?? false }
        wireIcons()
        clock.attach(self)
    }

    /// 0.4 A5: the facts Hidden Icons reads from the other modules and the status menu.
    private func wireIcons() {
        icons.displayTrialPending = { [weak self] in
            guard let self, self.isRunning(.displays),
                  let ctx = self.displays.pageEnvironment.context else { return false }
            return ctx.transactions.hasPendingTrial || ctx.transactions.isBusy
        }
        icons.awakeHolding = { [weak self] in
            guard let self, self.isRunning(.awake) else { return false }
            return self.awake.runtime.assertion != .off || self.awake.runtime.lidMode != .off
        }
        icons.ownItems = { [weak self] in self?.statusMenu.iconsOwnItems ?? [] }
    }

    /// The one-time migrations, in the R5-2 order: ledger → M3 (modules) → M4, M5, M10 (displays) → Awake
    /// inserted off for upgraders (§2.13, once: marker `awakeUpgrade.v1`) → 0.3.1 welcome → "New: Hidden Icons"
    /// for upgraders (0.4 H10, once: marker `iconsCard.v1`) → "New: Dock Previews" for upgraders (0.5 §4.20, once:
    /// marker `dockCard.v1`) → M1 → forced saves: modules, displays, Awake, Hidden
    /// Icons, Dock Previews, then the ledger last (the commit point; a crash before it re-runs migrations that are
    /// idempotent over what that run wrote). Returns M1's result when it ran in this launch.
    private static func runMigrations(modules: ConfigStore<ModulesConfig>, modulesExisted: Bool, v031Upgrader: Bool,
                                      displays: ConfigStore<DisplaysConfig>, awake: ConfigStore<AwakeConfig>,
                                      icons: ConfigStore<IconsConfig>, iconsApps: ConfigStore<IconsAppsState>,
                                      dock: ConfigStore<DockConfig>, ledger: ConfigStore<MigrationLedger>,
                                      toasts: ToastPresenter) -> AwakeMigrationResult? {
        var marks = ledger.value
        if !marks.has(.clockCard) {
            if v031Upgrader && !modules.value.needsOnboarding && !modules.value.isEnabled(.clock) && !modules.value.newModuleCards.contains(.clock) {
                modules.value.newModuleCards.append(.clock)
            }
            marks.record(.clockCard)
        }
        modules.value = modules.value.migrated(ledger: &marks)
        displays.value = displays.value.migrated(ledger: &marks)
        modules.value = modules.value.insertingAwakeForUpgrader(modulesExisted: modulesExisted, ledger: &marks)
        // 0.3.1 E1a: an upgrader's module settings existed before this launch (0.3.0 stored no last-run version), or
        // an earlier version ran (0.1 and 0.2 users skip onboarding; r2 C2-1).
        marks.recordV031Welcome(upgrader: v031Upgrader, canAsk: UpdaterController.gate == .ready)
        // 0.4 H10: "New: Hidden Icons" for upgraders with it off, once (marker `iconsCard.v1`).
        modules.value = modules.value.insertingIconsCard(upgrader: v031Upgrader, ledger: &marks)
        // 0.5 §4.20 (A8): "New: Dock Previews" for upgraders with it off, once (marker `dockCard.v1`).
        modules.value = modules.value.insertingDockCard(upgrader: v031Upgrader, ledger: &marks)
        // M1 (§4.6, R5-12): G's pure migration over the raw 0.2 JSON; the marker is recorded whatever it found.
        var m1: AwakeMigrationResult?
        if !marks.has(.fromDisplays) {
            let result = AwakeMigration.fromDisplays(rawJSON: ConfigStore<DisplaysConfig>.persistentData(forKey: displaysKey),
                                                     modulesEnabled: Set(modules.value.enabledModules),
                                                     awakeShortcuts: awake.value.shortcuts)
            if result != .nothing {
                var config = awake.value
                var modulesConfig = modules.value
                let enabled = result.apply(to: &config, modules: &modulesConfig)
                awake.value = config
                modules.value = modulesConfig
                if result.droppedShortcut { toasts.addRecentNotice(MigrationNotices.droppedShortcutText) }
                EventLog.shared.record(.modules, "Display sleep prevention moved to Awake: \(result.triggers.count) rules"
                                       + (enabled ? ", on" : ", off")
                                       + (result.pauseRulesShortcut != nil ? ", shortcut moved" : "")
                                       + (result.droppedShortcut ? ", shortcut removed" : ""))
            }
            marks.record(.fromDisplays)
            m1 = result
        }
        ledger.value = marks.sanitized()
        modules.save(force: true)
        displays.save(force: true)
        awake.save(force: true)
        // 0.4 A5: Hidden Icons' stores, sanitized on load, written back before the ledger commits.
        icons.save(force: true)
        iconsApps.save(force: true)
        // 0.5 H10 (A6a): Dock Previews' store, sanitized on load, written back before the ledger commits.
        dock.save(force: true)
        ledger.save(force: true)
        return m1
    }

    /// The M1 toast waits for the first activation of a rule M1 made. On later launches M1's result is computed
    /// again from the same raw JSON (M1 is deterministic: same ids, same names). With no such rule configured the
    /// toast can never show, and its marker is recorded so later launches skip this.
    private static func pendingM1Toast(_ m1: AwakeMigrationResult?, ledger: ConfigStore<MigrationLedger>,
                                       awake: ConfigStore<AwakeConfig>) -> (ruleIDs: Set<StableID>, displayNames: [String])? {
        guard ledger.value.has(.fromDisplays), !ledger.value.has(.fromDisplaysToast) else { return nil }
        let result = m1 ?? AwakeMigration.fromDisplays(
            rawJSON: ConfigStore<DisplaysConfig>.persistentData(forKey: displaysKey), modulesEnabled: [],
            awakeShortcuts: awake.value.shortcuts)
        let ids = Set(result.triggers.map(\.id))
        let configured = Set(awake.value.triggers.triggers.map(\.id))
        guard MigrationNotices.needsToastWatch(ledger: ledger.value, migratedRuleIDs: ids, configuredRuleIDs: configured)
        else {
            ledger.value.record(.fromDisplaysToast)
            ledger.flush()
            return nil
        }
        return (ids, result.migratedDisplayNames)
    }

    /// Shows the M1 toast at the first activation of a migrated rule, once.
    private func watchM1Toast() {
        guard m1Toast != nil else { return }
        m1ToastSink = awake.runtime.$activeTriggerIDs
            .receive(on: DispatchQueue.main)
            .sink { [weak self] active in MainActor.assumeIsolated { self?.m1RulesActive(active) } }
    }

    private func m1RulesActive(_ active: [StableID]) {
        guard let pending = m1Toast,
              MigrationNotices.toastDue(ledger: ledgerStore.value, migratedRuleIDs: pending.ruleIDs, activeRuleIDs: active)
        else { return }
        m1Toast = nil
        m1ToastSink = nil
        // Shown, or (while suppressed) in Recent Notices: either way it was said once.
        toasts.show(MigrationNotices.movedText(displayNames: pending.displayNames),
                    actions: [ToastAction(title: MigrationNotices.showInSettingsTitle) { [weak self] in
                        self?.openSettings(page: MigrationNotices.awakePage)
                    }], lifetime: lifetime)
        ledgerStore.value.record(.fromDisplaysToast)
        ledgerStore.flush()
    }

    // MARK: Lifecycle

    /// 0.3.1 E4: creates the updater when dyld loaded Sparkle (GUI mode only: AppDelegate calls it after
    /// `bootstrap()`, also in Safe Mode, where only checks the user starts run). Then the post-update notice and, on an
    /// upgrader's first 0.3.1 launch, Settings › General with the welcome card (E1a).
    func startUpdater() {
        guard updaterController == nil, !isShutDown else { return }
        if let controller = UpdaterController.make(
            facts: { [weak self] in self?.updateFacts ?? UpdatePolicy.Facts(lidModeOn: false, displayTrialPending: false,
                                                                           safeMode: false) },
            toast: { [weak self] text in
                guard let self else { return }
                self.toasts.show(text, lifetime: self.lifetime)
            },
            onChange: { [weak self] in
                guard let self else { return }
                self.updaterChanged.send()
                self.revision &+= 1
            }) {
            updaterController = controller
            relauncher.updater = controller
            revision &+= 1
            // A first launch opened onboarding inside bootstrap(), before the updater existed (r2 C2-1).
            onboarding.updaterDidStart()
        } else {
            EventLog.shared.record(.modules, "Updater unavailable: \(UpdaterController.gate)")
        }
        showUpdatedNotice()
        if isFirstV031Launch && showsV031Welcome && !modulesStore.value.needsOnboarding && !safeMode.isActive {
            openSettings(page: SettingsRootID.general)
        }
    }

    /// What can hold an update back (E4): lid-closed mode (also while it turns on or off), a display change waiting for
    /// Keep or Undo (or still being applied), Safe Mode.
    var updateFacts: UpdatePolicy.Facts {
        var displayBusy = false
        if isRunning(.displays), let ctx = displays.pageEnvironment.context {
            displayBusy = ctx.transactions.hasPendingTrial || ctx.transactions.isBusy
        }
        // Lid-closed mode holds updates from the password prompt until it has stopped (r1 C7).
        return UpdatePolicy.Facts(lidModeOn: UpdatePolicy.holdsUpdates(awake.runtime.lidMode),
                                  displayTrialPending: displayBusy, safeMode: safeMode.isActive)
    }

    /// E1: "Snaptic was updated to 0.3.2." once, on the first launch of the version Sparkle installed.
    private func showUpdatedNotice() {
        let defaults = UserDefaults.standard
        let recorded = defaults.string(forKey: UpdaterController.installingVersionKey)
        guard recorded != nil || defaults.object(forKey: UpdaterController.installingVersionKey) != nil else { return }
        defaults.removeObject(forKey: UpdaterController.installingVersionKey)
        let running = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard let text = UpdatePolicy.updatedNotice(recorded: recorded, running: running) else { return }
        EventLog.shared.record(.modules, "Updated to \(running)")
        var actions: [ToastAction] = []
        if let link = UpdatePolicy.releaseNotesURL(version: running), let url = URL(string: link) {
            actions.append(ToastAction(title: L("What’s New")) { NSWorkspace.shared.open(url) })
        }
        toasts.show(text, actions: actions, lifetime: lifetime)
    }

    // MARK: 0.3.1 welcome card (E1a)

    /// The card shows for upgraders until they're done with it, in builds that update themselves.
    var showsV031Welcome: Bool { updaterController != nil && ledgerStore.value.showsV031Welcome }

    /// The permissions the running modules need that macOS no longer grants (the card's re-grant rows).
    var v031RegrantRows: [Permission] {
        let needed = Set(modules.filter { isRunning($0.id) }.flatMap { $0.requiredPermissions })
        return HostUIRules.regrantRows(needed: needed, granted: permissions.granted)
    }

    /// The card hides itself once the update choice is made and nothing is left to grant again.
    func finishV031WelcomeIfDone() {
        guard showsV031Welcome,
              HostUIRules.welcomeFinished(updateChoiceMade: updaterController?.consentDecided ?? true,
                                          regrantRows: v031RegrantRows) else { return }
        dismissV031Welcome()
    }

    /// Done, or finished by itself.
    func dismissV031Welcome() {
        guard !ledgerStore.value.has(.v031WelcomeDone) else { return }
        ledgerStore.value.record(.v031WelcomeDone)
        ledgerStore.flush()
        revision &+= 1
    }

    /// Startup step 11–12: modules per settings, then the status items.
    func bootstrap() {
        permissions.relauncher = relauncher
        permissions.launchedBefore = !isFirstLaunch
        // Onboarding asks for permissions itself, afterwards (PLAN §3.7).
        permissions.holdAutomaticGuides = modulesStore.value.needsOnboarding
        setUpOtherApps()
        setUpControl()
        watchOutsideChanges()
        clock.bootstrap()
        toasts.onRecentChange = { [weak self] in self?.statusMenu.requestRebuild() }
        modulesStore.$value
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.scheduleApply() } }
            .store(in: &sinks)
        // "Scroll on a slider to adjust" lives in the Displays menu settings (MenuConfig).
        MenuSliderRow.scrollToAdjust = displaysStore.value.menu.scrollAdjustsSliders
        displaysStore.$value
            .map(\.menu.scrollAdjustsSliders)
            .removeDuplicates()
            .sink { on in MainActor.assumeIsolated { MenuSliderRow.scrollToAdjust = on } }
            .store(in: &sinks)
        watchM1Toast()
        applyNow()
        statusMenu.install()
        _ = settingsWindow   // listens for "open this Settings page" from Displays UI
        if modulesStore.value.needsOnboarding {
            onboarding.showIfNeeded()
        } else {
            requestLaunchPermissions()
        }
    }

    /// Quit path: stops modules in reverse order and flushes every store.
    func shutdown() {
        guard !isShutDown else { return }
        isShutDown = true
        applyWork?.cancel()
        applyWork = nil
        sinks.removeAll()
        m1ToastSink = nil
        controlServer.stop()
        otherApps.stop()
        // Before any module stops (code M9): Awake keeps its snapshot so a relaunch resumes.
        clock.shutdown()
        signals.isTerminating = true
        for id in ModuleID.allCases.reversed() where running[id] != nil { stopModule(id) }
        modulesStore.flush()
        displaysStore.flush()
        awakeStore.flush()
        awakeStateStore.flush()
        awakeHistoryStore.flush()
        iconsStore.flush()
        iconsAppsStore.flush()
        dockStore.flush()
        ledgerStore.flush()
        switcherSettings.flush()
        lifetime.end()
        statusMenu.remove()
    }

    /// Modules in start order.
    var modules: [any SnapticModule] { ModuleID.allCases.map { module($0) } }

    func module(_ id: ModuleID) -> any SnapticModule {
        switch id {
        case .windowSwitcher: return switcher
        case .displays: return displays
        case .awake: return awake
        case .hiddenIcons: return icons
        case .clock: return clock
        case .dockPreviews: return dock
        }
    }

    var runningModules: Set<ModuleID> { Set(running.keys) }

    func isRunning(_ id: ModuleID) -> Bool { running[id] != nil }

    #if DEBUG
    /// G3-5 (0.5 A6a): Dock Previews' Safe Mode path, read through its DEBUG state hook. Starts the module with a
    /// Safe Mode context, reads its state, its diagnostics and the live leases, and stops it again. Nil while the
    /// module runs (it's for `--selftest-launch`, where no module starts).
    func debugDockSafeModeProbe() -> (state: ModuleState, diagnostics: [String], liveLeases: Int)? {
        guard running[.dockPreviews] == nil else { return nil }
        let life = lifetime.child()
        defer { life.end() }
        let context = ModuleContext(
            safeMode: SafeModeState(isActive: true, reason: L("Started with --safe-mode.")), hotkeys: hotkeys,
            commands: commands, toasts: toasts, permissions: permissions, spawner: spawner, relauncher: relauncher,
            otherApps: otherApps, lifetime: life, requestMenuRebuild: {}, hostSignals: signals)
        dock.start(context)
        let read = dock.debugState
        let leases = WindowServices.shared.liveLeases
        dock.stop()
        return (read.state, read.diagnostics, leases)
    }
    #endif

    func setEnabled(_ enabled: Bool, _ id: ModuleID) {
        if id == .clock { _ = clock.change(master: enabled, mode: nil); return }
        modulesStore.value.setEnabled(enabled, for: id)
    }

    func openSettings(page: String? = nil) {
        settingsWindow.show(page: page)
    }

    // MARK: Applying

    private func scheduleApply() {
        applyWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.applyNow() }
        }
        applyWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.applyDelay, execute: work)
    }

    private func applyNow() {
        guard !isShutDown else { return }
        guard !applying else {
            scheduleApply()   // a module changed settings while starting: apply again after
            return
        }
        applying = true
        defer { applying = false }
        applyWork = nil
        let config = modulesStore.value
        otherApps.policy = config.otherApps
        if config.commandLine.enabled { controlServer.start() } else { controlServer.stop() }
        if signals.commandLineEnabled != config.commandLine.enabled { signals.commandLineEnabled = config.commandLine.enabled }
        let desired = Set(config.enabledModules).subtracting(disabledByDefaults)
        let transitions = ModuleTransitions.plan(order: ModuleID.allCases, running: runningModules, desired: desired)
        for id in transitions.stop { stopModule(id) }
        for id in transitions.start { startModule(id) }
        if !transitions.start.isEmpty && launchPermissionsRequested { requestPermissions(for: transitions.start) }
        statusMenu.applyPlan()
        revision &+= 1
    }

    private func startModule(_ id: ModuleID) {
        guard running[id] == nil else { return }
        let life = lifetime.child()
        running[id] = life
        let context = ModuleContext(
            safeMode: safeMode, hotkeys: hotkeys, commands: commands, toasts: toasts, permissions: permissions,
            spawner: spawner, relauncher: relauncher, otherApps: otherApps, lifetime: life,
            requestMenuRebuild: { [weak self] in self?.statusMenu.requestRebuild() },
            requestSettingsRefresh: { [weak self] in self?.revision &+= 1 },
            openSettings: { [weak self] page in self?.openSettings(page: page) },
            requestStatusPlan: { [weak self] in
                guard let self, !self.isShutDown else { return }
                self.statusMenu.applyPlan()
            },
            setPresence: { [weak self] id, presence in self?.modulesStore.value.setPresence(presence, for: id) },
            hostSignals: signals,
            moduleDiagnostics: { [weak self] id in
                guard let self else { return [] }
                let module = self.module(id)
                return module.state == .running ? module.diagnosticsLines() : []
            })
        module(id).start(context)
        EventLog.shared.record(.modules, "Module \(id.rawValue) started")
    }

    private func stopModule(_ id: ModuleID) {
        guard let life = running[id] else { return }
        module(id).stop()
        life.end()
        running[id] = nil
        EventLog.shared.record(.modules, "Module \(id.rawValue) stopped")
    }

    // MARK: Other display apps (PLAN §3.8)

    private func setUpOtherApps() {
        otherApps.policy = modulesStore.value.otherApps
        otherApps.onAppsAppeared = { [weak self] apps in
            guard let self, self.isRunning(.displays), self.modulesStore.value.otherApps == .pauseOverlapping,
                  let first = apps.first else { return }
            self.toasts.show(first.name + L(" is running, so Snaptic paused the Displays features it also controls."),
                             action: ToastAction(title: L("Run Both")) { [weak self] in
                                 self?.modulesStore.value.otherApps = .runBoth
                             }, lifetime: self.lifetime)
        }
        otherApps.onRunningChange = { [weak self] in
            self?.revision &+= 1
            self?.statusMenu.requestRebuild()
        }
        otherApps.start()
    }

    // MARK: Command line (PLAN §11)

    private func setUpControl() {
        controlServer.skipConfirmationAllowed = { [weak self] in
            self?.modulesStore.value.commandLine.maySkipConfirmation ?? false
        }
        controlServer.onStatusChange = { [weak self] in self?.revision &+= 1 }
        commands.onChange = { [weak self] in self?.revision &+= 1 }
        registerHostCommands()
    }

    private func registerHostCommands() {
        commands.register("version", policy: .read, offOnly: false, cliAllowed: true,
                          summary: L("Show Snaptic’s version"), lifetime: lifetime) { _, _ in
            let info = Bundle.main.infoDictionary
            let version = (info?["CFBundleShortVersionString"] as? String ?? "?") + " (" + (info?["CFBundleVersion"] as? String ?? "?") + ")"
            return .ok("Snaptic " + version)
        }
        commands.register("modules", policy: .read, offOnly: false, cliAllowed: true,
                          summary: L("List the modules and whether they run"), lifetime: lifetime) { [weak self] request, _ in
            guard let self else { return .failure(ControlExit.unavailable, "") }
            let rows: [(String, String)] = self.modules.map { module in
                let state: String
                switch module.state {
                case .running: state = "running"
                case .stopped: state = "off"
                case .degraded: state = "degraded"
                }
                return (module.id.rawValue, state)
            }
            if request.json {
                let object = Dictionary(uniqueKeysWithValues: rows)
                let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
                return .ok(String(decoding: data, as: UTF8.self))
            }
            return .ok(rows.map { $0.0 + "\t" + $0.1 }.joined(separator: "\n"))
        }
        commands.register("module disable", policy: .low, offOnly: true, cliAllowed: true,
                          summary: L("Turn a module off: module disable <windowSwitcher|displays|awake|hiddenIcons|dockPreviews|clock>"),
                          lifetime: lifetime) { [weak self] request, _ in
            guard let self else { return .failure(ControlExit.unavailable, "") }
            guard let name = request.arguments.first?.lowercased(),
                  let id = ModuleID.allCases.first(where: { $0.rawValue.lowercased() == name
                      || (name == "switcher" && $0 == .windowSwitcher) || (name == "icons" && $0 == .hiddenIcons)
                      || (name == "dock" && $0 == .dockPreviews) })
            else { return .failure(ControlExit.notFound, L("No such module.")) }
            self.setEnabled(false, id)
            return .ok()
        }
        commands.register("open-settings", policy: .low, offOnly: false, cliAllowed: true,
                          summary: L("Open Snaptic’s Settings, optionally at a page"), lifetime: lifetime) { [weak self] request, _ in
            let page = request.arguments.first.flatMap(SettingsWindowHost.validPageID)
            self?.settingsWindow.show(page: page, external: true)
            return .ok()
        }
        commands.register("safe-mode", policy: .read, offOnly: false, cliAllowed: true,
                          summary: L("Show whether Snaptic runs in Safe Mode"), lifetime: lifetime) { [weak self] _, _ in
            .ok(self?.safeMode.isActive == true ? "on" : "off")
        }
        commands.register("list", policy: .read, offOnly: false, cliAllowed: true,
                          summary: L("List the displays (number, key, name, size, state)"),
                          lifetime: lifetime) { [weak self] request, _ in
            self?.listDisplays(json: request.json) ?? .failure(ControlExit.unavailable, "")
        }
        commands.register("features", policy: .read, offOnly: false, cliAllowed: true,
                          summary: L("List the Displays features and whether they are on"), lifetime: lifetime) { [weak self] request, _ in
            self?.listFeatures(json: request.json) ?? .failure(ControlExit.unavailable, "")
        }
        commands.register("feature disable", policy: .low, offOnly: true, cliAllowed: true,
                          summary: L("Turn a Displays feature off: feature disable <feature>"),
                          lifetime: lifetime) { [weak self] request, _ in
            self?.disableFeature(request.arguments) ?? .failure(ControlExit.unavailable, "")
        }
    }

    /// `snaptic list`: numbers, names, keys and states only (no serials, EDID or window
    /// data). The number is the one bare CLI selectors and Identify use: the order of
    /// `DisplaySelectorResolver.ordered` (menu order, hidden displays included).
    private func listDisplays(json: Bool) -> ControlResponse {
        guard isRunning(.displays), let ctx = displays.pageEnvironment.context else {
            return .failure(ControlExit.unavailable, L("The Displays module is off."))
        }
        let list = DisplaySelectorResolver.ordered(ctx)
        let hidden = Set(ctx.config.value.menu.hiddenDisplays)
        if json {
            let rows: [[String: Any]] = list.enumerated().map { index, d in
                ["number": index + 1, "key": d.key.rawValue, "name": d.name, "main": d.isMain, "builtin": d.isBuiltin,
                 "online": d.isOnline, "active": d.isActive, "hiddenInMenu": hidden.contains(d.key),
                 "width": Int(d.bounds.width), "height": Int(d.bounds.height)]
            }
            let data = (try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])) ?? Data("[]".utf8)
            return .ok(String(decoding: data, as: UTF8.self))
        }
        guard !list.isEmpty else { return .ok(L("No displays.")) }
        return .ok(list.enumerated().map { index, d -> String in
            var flags: [String] = []
            if d.isMain { flags.append("main") }
            if d.isBuiltin { flags.append("built-in") }
            if !d.isActive { flags.append("off") }
            if d.mirrorOf != nil { flags.append("mirroring") }
            if hidden.contains(d.key) { flags.append("hidden") }
            let size = String(Int(d.bounds.width)) + "x" + String(Int(d.bounds.height))
            return [String(index + 1), d.key.rawValue, d.name, size, flags.joined(separator: ",")].joined(separator: "\t")
        }.joined(separator: "\n"))
    }

    /// `snaptic features`: the saved choice, whether it is in effect, and why not.
    private func listFeatures(json: Bool) -> ControlResponse {
        let raw = displaysStore.value.rawFeatures
        let runtime = displays.runtime
        let running = isRunning(.displays)
        let rows = DisplayFeature.allCases.map { feature -> (name: String, on: Bool, effective: Bool, note: String) in
            let note: String
            if case .unavailable(let reason)? = runtime.availability[feature] { note = reason }
            else if let reason = otherApps.pauseReason(for: feature) { note = reason }
            else { note = "" }
            return (feature.rawValue, FeatureGraph.rawState(feature, in: raw),
                    running && runtime.isEffective(feature), note)
        }
        if json {
            let objects: [[String: Any]] = rows.map { ["feature": $0.name, "on": $0.on, "effective": $0.effective, "note": $0.note] }
            let data = (try? JSONSerialization.data(withJSONObject: objects, options: [.sortedKeys])) ?? Data("[]".utf8)
            return .ok(String(decoding: data, as: UTF8.self))
        }
        return .ok(rows.map { row in
            let state = row.effective ? "active" : (row.on ? "on" : "off")
            return [row.name, state, row.note].filter { !$0.isEmpty }.joined(separator: "\t")
        }.joined(separator: "\n"))
    }

    /// `snaptic feature disable <feature>`: off only; protected features were refused by
    /// the registry before this runs.
    private func disableFeature(_ arguments: [String]) -> ControlResponse {
        guard arguments.count == 1, let feature = KitControl.feature(named: arguments[0]) else {
            return .failure(ControlExit.notFound, L("No such feature. Run “snaptic features” for the list."))
        }
        guard !FeatureGraph.alwaysOn.contains(feature) else {
            return .failure(ControlExit.refused, L("This feature is always on."))
        }
        displaysStore.value.features[feature] = false
        return .ok()
    }

    // MARK: Outside changes (PLAN §3.4)

    /// Hooks, actions and CLI settings changed by another process: say so (informational).
    private func watchOutsideChanges() {
        displaysStore.onExternalChange = { [weak self] old, new in
            guard let self else { return }
            if old.automation != new.automation {
                self.toasts.show(L("Hooks or custom actions were changed outside Snaptic."), lifetime: self.lifetime)
            }
        }
        modulesStore.onExternalChange = { [weak self] old, new in
            guard let self else { return }
            if old.commandLine != new.commandLine {
                self.toasts.show(L("Command-line settings were changed outside Snaptic."), lifetime: self.lifetime)
            }
        }
    }

    // MARK: Permissions

    /// One request per launch for what the running modules need (also when onboarding
    /// finishes).
    func requestLaunchPermissions() {
        guard !launchPermissionsRequested else { return }
        launchPermissionsRequested = true
        requestPermissions(for: Array(runningModules))
    }

    private func requestPermissions(for ids: [ModuleID]) {
        var reasons: [Permission: [String]] = [:]
        // 0.5 §4.14: Dock Previews asks for Accessibility in its own words, and for Screen Recording only from
        // onboarding or its page's row.
        for id in ModuleID.allCases where ids.contains(id) && id != .dockPreviews {
            let m = self.module(id)
            for permission in m.requiredPermissions { reasons[permission, default: []].append(m.title) }
        }
        for permission in Permission.allCases where permissions.state(permission) != .granted {
            if let names = reasons[permission] {
                permissions.request(permission, reason: L("Needed by ") + names.joined(separator: L(" and ")) + ".",
                                    lifetime: lifetime)
            }
            if permission == .accessibility, ids.contains(.dockPreviews) {
                permissions.request(permission, reason: L("Dock Previews needs it to read the Dock."), lifetime: lifetime)
            }
        }
    }

    // MARK: Reset

    /// General → Backup & Reset: every module stops, every setting goes back to its
    /// default, and Snaptic relaunches.
    func resetAllSettings() {
        let alert = NSAlert()
        alert.messageText = L("Reset all Snaptic settings?")
        var text = L("Every module, shortcut, menu, and display setting goes back to its default. Snaptic then restarts.")
        // 0.4 A7: the arrow's position goes too, so say so when Hidden Icons is on or was arranged.
        if modulesStore.value.isEnabled(.hiddenIcons) || iconsStore.value.arranged {
            text += " " + IconsPageRules.resetAllNote
        }
        alert.informativeText = text
        alert.addButton(withTitle: L("Reset"))
        alert.addButton(withTitle: L("Cancel"))
        alert.alertStyle = .warning
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard clock.resetAll() else { toasts.show(L("Clock settings could not be reset.")); return }
        signals.isTerminating = false
        for id in ModuleID.allCases.reversed() where running[id] != nil { stopModule(id) }
        sinks.removeAll()
        displaysStore.value = DisplaysConfig()
        // Awake: all three stores (history and state too); defaults keep pointer movement and Drive Alive off.
        awakeStore.value = AwakeConfig().restoringDefaults()
        awakeStateStore.value = AwakeRuntimeSnapshot()
        awakeHistoryStore.value = AwakeHistory()
        // 0.4 H6: both Hidden Icons stores (`arranged` too), the items' positions, visibility and the launch marker.
        iconsStore.value = IconsConfig()
        iconsAppsStore.value = IconsAppsState()
        Self.removeIconsDefaults()
        // 0.5 H10 (A6a): Dock Previews' settings, hidden apps included. The protected apps are the switcher's.
        dockStore.value = DockConfig()
        switcherSettings.reset()
        switcherSettings.resetPrivacy()   // 0.5 §4.10: the switcher's Restore Defaults keeps them; this doesn't.
        // 0.3.1 E4: Sparkle's own keys go too (the update consent is asked again).
        for key in UpdateDefaultsKeys.all { UserDefaults.standard.removeObject(forKey: key) }
        modulesStore.flush()
        displaysStore.flush()
        awakeStore.flush()
        awakeStateStore.flush()
        awakeHistoryStore.flush()
        iconsStore.flush()
        iconsAppsStore.flush()
        dockStore.flush()
        switcherSettings.flush()
        EventLog.shared.record(.modules, "All settings reset")
        relauncher.relaunch(reason: "settings reset")
    }

    /// The status items' `NSStatusItem Preferred Position Snaptic.icons.*` / `Visible` keys and the launch marker.
    private static func removeIconsDefaults() {
        let prefixes = [IconsSeeding.keyPrefix + IconsItemRole.autosavePrefix,
                        "NSStatusItem Visible " + IconsItemRole.autosavePrefix]
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where prefixes.contains(where: key.hasPrefix) {
            defaults.removeObject(forKey: key)
        }
        defaults.removeObject(forKey: IconsModule.launchSeenKey)
    }
}
