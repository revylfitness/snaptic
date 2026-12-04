import AppKit
import SnapticKit
import UniformTypeIdentifiers

/// Settings export and import (PLAN §3.4). Exports leave out hooks, actions, CLI settings,
/// the DisplayKey salt, DDC unlocks, "Allow without asking" flags, preset trust and the
/// sensitive toggles (Kit `KitBackup`); imports strip the same fields even if present, keep
/// the current values for them, show what would change, and apply only after a yes.
/// Awake (0.3 §3.6) goes through `AwakeConfig.exportable(includeTriggers:)` and `KitBackup.importAwake`
/// (`importable(current:)` last): no Drive Alive, pointer movement, recent apps or launch session either way, rules
/// only when the user ticks them, guards only stricter, and every safety-related change listed first in full.
/// Hidden Icons (0.4 H7) goes through `KitBackup.iconsSectionData` and `importIcons`: its settings without `arranged`,
/// never the apps store (bundle ids, choices, new-icon list) or icon positions.
/// Dock Previews (0.5 H10) goes through `KitBackup.dockSectionData` and `importDock`: every setting, the apps hidden
/// from Dock previews included. The protected apps stay in the switcher section, and an import only adds to them.
/// Picked files follow §4.10(6): O_NONBLOCK|O_NOFOLLOW, a regular file, ≤ 1 MB, read off main.
@MainActor enum Backup {
    static let fileExtension = "snapticbackup"

    // MARK: Export

    /// `includeAwakeRules`: General's "Include automatic-session rules (contains app, device and network names)"
    /// checkbox (off by default, 0.3 §4.3); `AwakeConfig.exportable(includeTriggers:)`.
    static func export(host: ModuleHost, includeAwakeRules: Bool = false) {
        guard let document = makeDocument(host: host, includeAwakeRules: includeAwakeRules) else {
            host.toasts.show(L("The settings couldn’t be exported."))
            return
        }
        let panel = NSSavePanel()
        panel.title = L("Export Snaptic Settings")
        panel.nameFieldStringValue = "Snaptic Settings." + fileExtension
        panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .json]
        panel.canCreateDirectories = true
        ActivationPolicyController.shared.activate(.savePanel)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try document.write(to: url, options: [.atomic])
            EventLog.shared.record(.modules, includeAwakeRules ? "Settings exported with Awake rules" : "Settings exported")
            host.toasts.show(L("Settings exported."))
        } catch {
            host.toasts.show(L("The settings couldn’t be saved there."))
        }
    }

    static func makeDocument(host: ModuleHost, includeAwakeRules: Bool = false) -> Data? {
        let encoder = JSONEncoder()
        var sections: [String: Data] = [:]
        if let data = try? encoder.encode(host.switcherSettings.config) { sections[KitBackup.switcherSection] = data }
        if let data = try? encoder.encode(host.modulesStore.value) { sections[KitBackup.modulesSection] = data }
        if let data = try? encoder.encode(host.displaysStore.value) { sections[KitBackup.displaysSection] = data }
        if let data = KitBackup.awakeSectionData(host.awakeStore.value, includeTriggers: includeAwakeRules) {
            sections[KitBackup.awakeSection] = data
        }
        if let data = KitBackup.iconsSectionData(host.iconsStore.value) { sections[KitBackup.iconsSection] = data }
        if let data = KitBackup.dockSectionData(host.dockStore.value) { sections[KitBackup.dockSection] = data }
        sections[KitBackup.clockSection] = try? encoder.encode(host.clockStore.value)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let created = ISO8601DateFormatter().string(from: Date())
        return KitBackup.makeDocument(sections: sections, created: created, appVersion: version)
    }

    // MARK: Import

    static func `import`(host: ModuleHost) {
        let panel = NSOpenPanel()
        panel.title = L("Import Snaptic Settings")
        panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .json, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        ActivationPolicyController.shared.activate(.savePanel)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.path
        Task { @MainActor [weak host] in
            let result = await Task.detached(priority: .userInitiated) { Backup.readPickedFile(path) }.value
            guard let host else { return }
            switch result {
            case .failure(let error):
                host.toasts.show(error.message)
            case .success(let data):
                preview(data, host: host)
            }
        }
    }

    /// §4.10(6): no symlinks, regular file only, ≤ 1 MB, never blocks on a FIFO.
    nonisolated static func readPickedFile(_ path: String) -> Result<Data, BackupFileError> {
        let fd = open(path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return .failure(BackupFileError(L("The file couldn’t be opened."))) }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            return .failure(BackupFileError(L("That isn’t a regular file.")))
        }
        guard info.st_size <= off_t(KitBackup.maxBytes) else { return .failure(BackupFileError(BackupError.tooLarge.message)) }
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 65_536)
        while data.count <= KitBackup.maxBytes {
            let n = chunk.withUnsafeMutableBytes { raw in read(fd, raw.baseAddress, raw.count) }
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { break }
            data.append(contentsOf: chunk[0..<n])
        }
        guard data.count <= KitBackup.maxBytes else { return .failure(BackupFileError(BackupError.tooLarge.message)) }
        return .success(data)
    }

    /// Decodes, merges over the current settings, shows what changes, applies on a yes.
    private static func preview(_ data: Data, host: ModuleHost) {
        let sections: [String: Data]
        switch KitBackup.parseDocument(data) {
        case .success(let parsed): sections = parsed
        case .failure(let error):
            host.toasts.show(error.message)
            return
        }
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var safety: [String] = []
        var other: [String] = []
        var newSwitcher: Config?
        var newModules: ModulesConfig?
        var newDisplays: DisplaysConfig?
        var newAwake: AwakeConfig?
        var newIcons: IconsConfig?
        var newDock: DockConfig?

        /// Builds the imported value from the section and the current JSON; collects the preview lines, which compare
        /// the current value with exactly what would be stored. Nil when nothing usable.
        func prepare<T: Codable>(_ section: String, label: String, current: T,
                                 build: (_ imported: Data, _ before: Data) -> T?) -> T? {
            guard let imported = sections[section], let before = try? encoder.encode(current),
                  let value = build(imported, before), let after = try? encoder.encode(value) else { return nil }
            let lines = KitBackup.previewChanges(section: section, from: before, to: after, limit: 50)
            safety += lines.safety.map { label + $0 }
            other += lines.other.map { label + $0 }
            return value
        }
        /// The generic path: merge over the current JSON, then decode and sanitize.
        func generic<T>(_ section: String, _ decode: @escaping (Data) -> T?) -> (Data, Data) -> T? {
            { imported, before in KitBackup.merge(current: before, imported: imported, section: section).flatMap(decode) }
        }
        newSwitcher = prepare(KitBackup.switcherSection, label: L("Window Switcher: "), current: host.switcherSettings.config,
                              build: generic(KitBackup.switcherSection) { (try? decoder.decode(Config.self, from: $0))?.sanitized() })
        newModules = prepare(KitBackup.modulesSection, label: L("Modules: "), current: host.modulesStore.value,
                             build: generic(KitBackup.modulesSection) { (try? decoder.decode(ModulesConfig.self, from: $0))?.sanitized() })
        newDisplays = prepare(KitBackup.displaysSection, label: L("Displays: "), current: host.displaysStore.value,
                              build: generic(KitBackup.displaysSection) {
                                  (try? decoder.decode(DisplaysConfig.self, from: $0))?.sanitized()
                              })
        // Awake: KitBackup merges, sanitizes and applies `importable(current:)` last (security L5).
        let currentAwake = host.awakeStore.value
        newAwake = prepare(KitBackup.awakeSection, label: L("Awake: "), current: currentAwake) { imported, _ in
            KitBackup.importAwake(current: currentAwake, imported: imported)
        }
        let currentIcons = host.iconsStore.value
        newIcons = prepare(KitBackup.iconsSection, label: L("Hidden Icons: "), current: currentIcons) { imported, _ in
            KitBackup.importIcons(current: currentIcons, imported: imported)
        }
        let currentDock = host.dockStore.value
        newDock = prepare(KitBackup.dockSection, label: L("Dock Previews: "), current: currentDock) { imported, _ in
            KitBackup.importDock(current: currentDock, imported: imported)
        }
        let newClock = prepare(KitBackup.clockSection, label: L("Clock: "), current: host.clockStore.value,
                               build: generic(KitBackup.clockSection) { (try? decoder.decode(ClockConfig.self, from: $0))?.sanitized() })
        let total = safety.count + other.count
        guard total > 0 else {
            host.toasts.show(L("The backup matches your current settings."))
            return
        }

        // Safety-related changes come first and are never shortened; the rest is.
        var text = ""
        if !safety.isEmpty {
            text += L("Safety-related changes:") + "\n" + safety.joined(separator: "\n") + "\n\n"
        }
        if !other.isEmpty {
            let shown = other.prefix(15).joined(separator: "\n")
            let more = other.count > 15 ? "\n" + L("…and ") + String(other.count - 15) + L(" more") : ""
            text += (safety.isEmpty ? L("These settings change:") : L("Other changes:")) + "\n" + shown + more + "\n\n"
        }
        text += L("Hooks, actions, command-line settings, auto-disconnect exceptions, and “allow” switches are never imported. Protected apps are only ever added.")
        if newAwake != nil {
            text += "\n\n" + L("Awake’s Drive Alive disks, pointer movement, recent apps, and launch session are never imported, and its battery and power limits only get stricter.")
        }

        let alert = NSAlert()
        alert.messageText = L("Import these settings?")
        if text.split(separator: "\n", omittingEmptySubsequences: false).count > 24 {
            alert.informativeText = L("Review every change before importing.")
            alert.accessoryView = scrollingText(text)
        } else {
            alert.informativeText = text
        }
        alert.addButton(withTitle: L("Import"))
        alert.addButton(withTitle: L("Cancel"))
        ActivationPolicyController.shared.activate(.alert)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if newModules != nil || newClock != nil {
            guard host.clock.applyBackup(modules: newModules ?? host.modulesStore.value, config: newClock ?? host.clockStore.value) else {
                host.toasts.show(L("Clock could not verify the imported settings.")); return
            }
        }
        if let newSwitcher { host.switcherSettings.config = newSwitcher }
        if let newDisplays { host.displaysStore.value = newDisplays }
        if let newAwake { host.awakeStore.value = newAwake }
        if let newIcons { host.iconsStore.value = newIcons }
        if let newDock { host.dockStore.value = newDock }
        EventLog.shared.record(.modules, "Settings imported: \(total) changes, \(safety.count) safety-related")
        host.toasts.show(L("Settings imported."))
    }
}

extension Backup {
    /// A read-only, selectable, scrolling list for long previews (nothing is cut off).
    fileprivate static func scrollingText(_ text: String) -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 440, height: 300))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let view = NSTextView(frame: scroll.bounds)
        view.isEditable = false
        view.isSelectable = true
        view.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        view.string = text
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        scroll.documentView = view
        return scroll
    }
}

struct BackupFileError: Error, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
}
