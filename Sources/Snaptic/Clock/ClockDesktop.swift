import AppKit
import CryptoKit
import SwiftUI
import SnapticKit

fileprivate extension CGRect {
    var clockRect: ClockRect { ClockRect(x: minX, y: minY, width: width, height: height) }
}
fileprivate extension ClockRect {
    var native: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

private final class ClockWindow: NSWindow, ActivationNeutralWindow {
    var editing = false
    override var canBecomeKey: Bool { editing }
    override var canBecomeMain: Bool { false }
}

/// Input exists only during an expressly requested move. Ordinary clock windows ignore all mouse events.
private final class ClockHandle: NSView {
    weak var desktop: ClockDesktop?
    var displayID: CGDirectDisplayID = 0
    private var origin: CGPoint?, initial: CGPoint?
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        desktop?.selectForMove(displayID)
        initial = NSEvent.mouseLocation; origin = window?.frame.origin
        window?.makeFirstResponder(self)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let initial, let origin else { return }
        desktop?.position(CGPoint(x: origin.x + NSEvent.mouseLocation.x - initial.x,
                                  y: origin.y + NSEvent.mouseLocation.y - initial.y))
    }
    override func keyDown(with event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.keyCode {
        case 36, 76: if !event.isARepeat { desktop?.endMove(true) }
        case 53: desktop?.endMove(false)
        case 123: desktop?.nudge(-step, 0)
        case 124: desktop?.nudge(step, 0)
        case 125: desktop?.nudge(0, -step)
        case 126: desktop?.nudge(0, step)
        default: super.keyDown(with: event)
        }
    }
}

private func clockDisplayChanged(_ id: CGDirectDisplayID, _ flags: CGDisplayChangeSummaryFlags, _ ptr: UnsafeMutableRawPointer?) {
    guard let ptr else { return }
    let box = Unmanaged<CallbackTarget<ClockDesktop>>.fromOpaque(ptr).takeUnretainedValue()
    if Thread.isMainThread {
        MainActor.assumeIsolated { box.target?.topology(begin: flags.contains(.beginConfigurationFlag)) }
    } else {
        DispatchQueue.main.async { box.target?.topology(begin: flags.contains(.beginConfigurationFlag)) }
    }
}

@MainActor final class ClockDesktop: NSObject {
    struct Display: Identifiable {
        let id: CGDirectDisplayID, screen: NSScreen
        let placement: String?, original: String?, privateKey: String?
        var main: Bool { id == CGMainDisplayID() }
    }
    weak var module: ClockModule?
    private var surfaces: [CGDirectDisplayID: ClockWindow] = [:]
    private(set) var displays: [Display] = []
    private var tick: Timer?, expiry: Timer?, rebuild: DispatchWorkItem?
    private var registration: UnsafeMutableRawPointer?
    private var stable = false, topologyRevision = 0, running = false
    private var suspensions: Set<Notification.Name> = []
    private(set) var moving: CGDirectDisplayID?
    private var draft = ClockMoveDraft()
    private var temporary: CGDirectDisplayID?, temporaryPosition: ClockCenter?
    private var previousApp: NSRunningApplication?
    var count: Int { surfaces.count }
    var visibleIDs: [CGDirectDisplayID] { displays.map(\.id).filter { surfaces[$0] != nil } }
    private static let locks = Notification.Name("com.apple.screenIsLocked")
    private static let unlocks = Notification.Name("com.apple.screenIsUnlocked")
    private static let saver = Notification.Name("com.apple.screensaver.didstart")
    private static let unsaver = Notification.Name("com.apple.screensaver.didstop")
    private static let pairs = [NSWorkspace.didWakeNotification: NSWorkspace.willSleepNotification,
                                NSWorkspace.screensDidWakeNotification: NSWorkspace.screensDidSleepNotification,
                                NSWorkspace.sessionDidBecomeActiveNotification: NSWorkspace.sessionDidResignActiveNotification]
    func start() {
        guard !running else { return }
        running = true
        let ref = Unmanaged.passRetained(CallbackTarget(self)).toOpaque()
        if CGDisplayRegisterReconfigurationCallback(clockDisplayChanged, ref) == .success { registration = ref; stable = true }
        else { Unmanaged<CallbackTarget<ClockDesktop>>.fromOpaque(ref).release() }
        let ws = NSWorkspace.shared.notificationCenter
        for (up, down) in Self.pairs {
            ws.addObserver(self, selector: #selector(suspend(_:)), name: down, object: nil)
            ws.addObserver(self, selector: #selector(resume(_:)), name: up, object: nil)
        }
        let dist = DistributedNotificationCenter.default()
        for down in [Self.locks, Self.saver] { dist.addObserver(self, selector: #selector(suspend(_:)), name: down, object: nil) }
        for up in [Self.unlocks, Self.unsaver] { dist.addObserver(self, selector: #selector(resume(_:)), name: up, object: nil) }
        NotificationCenter.default.addObserver(self, selector: #selector(screenParameters), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        render()
    }
    func stop() {
        running = false; stable = false; rebuild?.cancel(); rebuild = nil
        retire(); clearTemporary(); displays = []; suspensions.removeAll()
        if let ref = registration {
            CGDisplayRemoveReconfigurationCallback(clockDisplayChanged, ref)
            let box = Unmanaged<CallbackTarget<ClockDesktop>>.fromOpaque(ref).takeRetainedValue()
            box.target = nil; registration = nil
        }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }
    private var sessionReady: Bool {
        guard let facts = CGSessionCopyCurrentDictionary() as? [String: Any],
              (facts[kCGSessionOnConsoleKey as String] as? Bool) == true,
              (facts[kCGSessionLoginDoneKey as String] as? Bool) == true,
              let uid = facts[kCGSessionUserIDKey as String] as? NSNumber, uid.uint32Value == getuid(),
              facts["CGSSessionScreenIsLocked"] == nil || (facts["CGSSessionScreenIsLocked"] as? Bool) == false else { return false }
        return suspensions.isEmpty
    }
    @objc private func suspend(_ n: Notification) { suspensions.insert(n.name); clearTemporary(); retire(); module?.changed() }
    @objc private func resume(_ n: Notification) {
        if let down = Self.pairs[n.name] ?? [Self.unlocks: Self.locks, Self.unsaver: Self.saver][n.name] { suspensions.remove(down) }
        render()
    }
    @objc private func screenParameters() { topology(begin: false) }
    func topology(begin: Bool) {
        guard running else { return }
        stable = false; clearTemporary(); topologyRevision &+= 1; let rev = topologyRevision
        retire(); displays = []; module?.changed(); rebuild?.cancel()
        guard !begin, registration != nil else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.running, self.topologyRevision == rev else { return }
                self.stable = true; self.render()
            }
        }
        rebuild = work; DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }
    func retire() {
        expiry?.invalidate(); expiry = nil; tick?.invalidate(); tick = nil
        for w in surfaces.values { w.alphaValue = 0; w.orderOut(nil); w.close() }
        surfaces.removeAll(); moving = nil; previousApp = nil; draft = ClockMoveDraft()
    }
    func clearTemporary() { temporary = nil; temporaryPosition = nil }
    private func inventory(_ salt: Data) -> [Display] {
        guard let online = ClockTopology.online() else { return [] }
        let strong = ClockTopology.admitted()
        let internalUnits = ClockTopology.physicalWiredUnits(internalPanel: true) ?? []
        let builtins = online.filter { CGDisplayIsBuiltin($0) != 0 }
        let mirror = online.contains(where: ClockTopology.mirror)
        func hash(_ s: String) -> String {
            SHA256.hash(data: salt + Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        return NSScreen.screens.compactMap { s in
            guard let id = ClockTopology.screenID(s), online.contains(id), CGDisplayIsActive(id) != 0,
                  CGDisplayIsAsleep(id) == 0, CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay else { return nil }
            let builtin = builtins == [id] && !mirror && CGDisplayIsBuiltin(id) != 0
            let original = builtin ? hash("built-in") : strong[id]?.token(salt)
            let verifiedInternal = builtin && ClockTopology.eligible(ClockUnit(id), onlineUnits: online.compactMap(ClockUnit.init),
                                                                     wired: internalUnits, mirrored: mirror)
            let privateToken = verifiedInternal ? original : strong[id]?.token(salt)
            let suggestion = CGDisplayCreateUUIDFromDisplayID(id).map { hash(CFUUIDCreateString(nil, $0.takeRetainedValue()) as String) }
            return Display(id: id, screen: s, placement: original ?? suggestion, original: original, privateKey: privateToken)
        }
    }
    private func allows(_ d: Display) -> Bool {
        guard let p = module?.persistence.policy else { return false }
        switch p.sharing {
        case .normal: return true
        case .hideAll: return false
        case .privateOnly: return d.privateKey.map(p.allowed.contains) == true
        }
    }
    var missingOriginals: Bool {
        guard let c = module?.config.value, c.target == .selected else { return false }
        return !displays.contains { $0.original.map(c.selected.contains) == true }
    }
    var canSubstitute: Bool {
        missingOriginals && stable && sessionReady && module?.desktopEnabled == true && displays.contains { $0.main && allows($0) }
    }
    func useMain() {
        guard canSubstitute, let d = displays.first(where: \.main) else { return }
        temporary = d.id; temporaryPosition = nil; render()
    }
    func render() {
        retire()
        defer { module?.changed() }
        guard running, stable, let module, sessionReady else { return }
        module.persistence.readPresentation()
        displays = inventory(module.persistence.policy.salt)
        let c = module.config.value
        if !missingOriginals || !displays.contains(where: { $0.id == temporary && $0.main && allows($0) }) { clearTemporary() }
        guard module.desktopEnabled, let target = c.target else { return }
        for d in displays where allows(d) {
            let selected = target == .main ? d.main : target == .all || d.original.map(c.selected.contains) == true || d.id == temporary
            guard selected else { continue }
            var p = d.placement.flatMap { c.positions[$0] }
            if d.id == temporary { p = ClockPosition(); p?.center = temporaryPosition }
            let frame = c.frame(visible: d.screen.visibleFrame.clockRect, screen: d.screen.frame.clockRect, position: p).native
            guard frame.width >= 1, frame.height >= 1 else { continue }
            let w = ClockWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.title = L("Desktop Clock"); w.isReleasedWhenClosed = false; w.animationBehavior = .none
            w.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            surfaces[d.id] = w; paint(w, d, date: .now); w.setFrame(frame, display: false)
            w.alphaValue = c.opacity; w.orderFrontRegardless()
        }
        if !surfaces.isEmpty { scheduleTick() }
    }
    private func paint(_ w: ClockWindow, _ d: Display, date: Date) {
        guard let c = module?.config.value else { return }
        let layout = d.placement.flatMap { c.positions[$0]?.layout } ?? c.layout
        let face = ClockFace(date: date, look: c.look, stacked: layout.stacked(on: d.screen.frame.clockRect))
        let root = AnyView(face.background { face.backgroundView }.accessibilityHidden(true))
        if let view = w.contentView as? NSHostingView<AnyView> { view.rootView = root }
        else { w.contentView = NSHostingView(rootView: root) }
    }
    func refreshTime() {
        tick?.invalidate(); tick = nil
        guard running, !surfaces.isEmpty else { return }
        guard sessionReady, stable, module?.desktopEnabled == true else { retire(); module?.changed(); return }
        let now = Date()
        for d in displays { if let w = surfaces[d.id] { paint(w, d, date: now) } }
        scheduleTick()
    }
    private func scheduleTick() {
        let next = Calendar.current.dateInterval(of: .minute, for: .now)?.end ?? Date.now.addingTimeInterval(60)
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.refreshTime() } }
        tick = t; RunLoop.main.add(t, forMode: .common)
    }
    func beginMove(_ wanted: CGDirectDisplayID? = nil) {
        guard moving == nil, sessionReady, let id = wanted ?? visibleIDs.first, surfaces[id] != nil else { return }
        previousApp = NSWorkspace.shared.frontmostApplication; moving = id; draft = ClockMoveDraft()
        for (displayID, window) in surfaces { installHandle(in: window, displayID: displayID) }
        ActivationPolicyController.shared.activate(.clockMove)
        selectForMove(id); module?.changed()
    }
    func selectForMove(_ id: CGDirectDisplayID) {
        guard moving != nil, let w = surfaces[id],
              let handle = w.contentView?.subviews.compactMap({ $0 as? ClockHandle }).first else { return }
        let changed = moving != id
        moving = id; w.makeKeyAndOrderFront(nil); w.makeFirstResponder(handle); resetExpiry()
        if changed { module?.changed() }
    }
    private func installHandle(in w: ClockWindow, displayID: CGDirectDisplayID) {
        guard let content = w.contentView else { return }
        w.editing = true; w.ignoresMouseEvents = false
        w.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        let handle = ClockHandle(frame: content.bounds); handle.desktop = self; handle.displayID = displayID
        handle.autoresizingMask = [.width, .height]; content.addSubview(handle)
        let bar = NSStackView(views: [NSTextField(labelWithString: L("Drag to move")), NSButton(title: L("Done"), target: self, action: #selector(done)),
                                      NSButton(title: L("Cancel"), target: self, action: #selector(cancel))])
        let backdrop = NSVisualEffectView(); backdrop.material = .popover; backdrop.state = .active
        for v in [backdrop, bar] { v.translatesAutoresizingMaskIntoConstraints = false }
        handle.addSubview(backdrop); backdrop.addSubview(bar)
        NSLayoutConstraint.activate([backdrop.centerXAnchor.constraint(equalTo: handle.centerXAnchor), backdrop.topAnchor.constraint(equalTo: handle.topAnchor, constant: 4),
                                     bar.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 6), bar.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -6),
                                     bar.topAnchor.constraint(equalTo: backdrop.topAnchor, constant: 2), bar.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor, constant: -2)])
        w.orderFrontRegardless()
    }
    @objc private func done() { endMove(true) }
    @objc private func cancel() { endMove(false) }
    private func resetExpiry() {
        expiry?.invalidate()
        let t = Timer(timeInterval: 300, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.endMove(false) } }
        expiry = t; RunLoop.main.add(t, forMode: .common)
    }
    func nudge(_ dx: CGFloat, _ dy: CGFloat) {
        guard let moving, let w = surfaces[moving] else { return }
        position(CGPoint(x: w.frame.minX + dx, y: w.frame.minY + dy))
    }
    func position(_ p: CGPoint) {
        guard let moving, let w = surfaces[moving], let d = displays.first(where: { $0.id == moving }) else { return }
        let bounds = d.screen.visibleFrame.insetBy(dx: 16, dy: 16)
        w.setFrameOrigin(CGPoint(x: min(max(p.x, bounds.minX), bounds.maxX - w.frame.width),
                                 y: min(max(p.y, bounds.minY), bounds.maxY - w.frame.height)))
        let b = d.screen.visibleFrame
        draft.stage(ClockCenter(x: (w.frame.midX-b.minX)/b.width, y: (w.frame.midY-b.minY)/b.height),
                    key: d.placement, isTemporary: temporary == moving)
        resetExpiry()
    }
    func endMove(_ save: Bool) {
        guard moving != nil else { return }
        let previous = previousApp
        module?.persistence.readPresentation()
        if save, stable, sessionReady, let module, module.desktopEnabled,
           displays.filter({ surfaces[$0.id] != nil }).allSatisfy(allows) {
            let edits = draft
            if let center = edits.temporary { temporaryPosition = center }
            if !edits.positions.isEmpty { module.edit { edits.apply(to: &$0) } }
        }
        render()
        if previous?.processIdentifier != getpid(), NSApp.isActive { previous?.activate(options: []) }
    }
}
