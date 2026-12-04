import AppKit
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
    private var origin: CGPoint?, initial: CGPoint?
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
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
    weak var module: ClockModule?
    private var surface: (window: ClockWindow, displayID: CGDirectDisplayID)?
    private var tick: Timer?, expiry: Timer?, rebuild: DispatchWorkItem?
    private var registration: UnsafeMutableRawPointer?
    private var stable = false, topologyRevision = 0, running = false
    private var suspensions: Set<Notification.Name> = []
    private(set) var moving = false
    private var draftCenter: ClockCenter?
    private var previousApp: NSRunningApplication?
    var count: Int { surface == nil ? 0 : 1 }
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
        retire(); suspensions.removeAll()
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
    @objc private func suspend(_ n: Notification) { suspensions.insert(n.name); retire(); module?.changed() }
    @objc private func resume(_ n: Notification) {
        if let down = Self.pairs[n.name] ?? [Self.unlocks: Self.locks, Self.unsaver: Self.saver][n.name] { suspensions.remove(down) }
        render()
    }
    @objc private func screenParameters() { topology(begin: false) }
    func topology(begin: Bool) {
        guard running else { return }
        stable = false; topologyRevision &+= 1; let rev = topologyRevision
        retire(); module?.changed(); rebuild?.cancel()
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
        if let w = surface?.window { w.alphaValue = 0; w.orderOut(nil); w.close() }
        surface = nil; moving = false; previousApp = nil; draftCenter = nil
    }
    /// NSScreen.main follows keyboard focus. Clock follows the system's designated main display instead.
    private func mainScreen() -> (id: CGDirectDisplayID, screen: NSScreen)? {
        guard running, stable, sessionReady, let module, module.desktopEnabled else { return nil }
        let main = CGMainDisplayID()
        guard CGDisplayIsActive(main) != 0, CGDisplayIsAsleep(main) == 0 else { return nil }
        for screen in NSScreen.screens {
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
                  module.config.value.allowsDesktop(on: id, main: main, sharing: module.persistence.policy.sharing) else { continue }
            return (id, screen)
        }
        return nil
    }
    func render() {
        retire()
        defer { module?.changed() }
        guard let module else { return }
        module.persistence.readPresentation()
        guard let display = mainScreen() else { return }
        let c = module.config.value
        let frame = c.frame(visible: display.screen.visibleFrame.clockRect, screen: display.screen.frame.clockRect).native
        guard frame.width >= 1, frame.height >= 1 else { return }
        let w = ClockWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.title = L("Desktop Clock"); w.isReleasedWhenClosed = false; w.animationBehavior = .none
        w.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.ignoresMouseEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        surface = (w, display.id); paint(w, display.screen, date: .now); w.setFrame(frame, display: false)
        w.alphaValue = c.opacity; w.orderFrontRegardless(); scheduleTick()
    }
    private func paint(_ w: ClockWindow, _ screen: NSScreen, date: Date) {
        guard let c = module?.config.value else { return }
        let face = ClockFace(date: date, look: c.look, stacked: c.layout.stacked(on: screen.frame.clockRect))
        let root = AnyView(face.background { face.backgroundView }.accessibilityHidden(true))
        if let view = w.contentView as? NSHostingView<AnyView> { view.rootView = root }
        else { w.contentView = NSHostingView(rootView: root) }
    }
    func refreshTime() {
        tick?.invalidate(); tick = nil
        guard let surface else { return }
        guard let display = mainScreen(), display.id == surface.displayID else { render(); return }
        paint(surface.window, display.screen, date: .now); scheduleTick()
    }
    private func scheduleTick() {
        let next = Calendar.current.dateInterval(of: .minute, for: .now)?.end ?? Date.now.addingTimeInterval(60)
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.refreshTime() } }
        tick = t; RunLoop.main.add(t, forMode: .common)
    }
    func beginMove() {
        guard !moving, let surface, let display = mainScreen(), surface.displayID == display.id,
              let content = surface.window.contentView else { return }
        let w = surface.window
        previousApp = NSWorkspace.shared.frontmostApplication; moving = true; draftCenter = nil
        w.editing = true; w.ignoresMouseEvents = false
        w.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        let handle = ClockHandle(frame: content.bounds); handle.desktop = self
        handle.autoresizingMask = [.width, .height]; content.addSubview(handle)
        let bar = NSStackView(views: [NSTextField(labelWithString: L("Drag to move")), NSButton(title: L("Done"), target: self, action: #selector(done)),
                                      NSButton(title: L("Cancel"), target: self, action: #selector(cancel))])
        let backdrop = NSVisualEffectView(); backdrop.material = .popover; backdrop.state = .active
        for v in [backdrop, bar] { v.translatesAutoresizingMaskIntoConstraints = false }
        handle.addSubview(backdrop); backdrop.addSubview(bar)
        NSLayoutConstraint.activate([backdrop.centerXAnchor.constraint(equalTo: handle.centerXAnchor), backdrop.topAnchor.constraint(equalTo: handle.topAnchor, constant: 4),
                                     bar.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 6), bar.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -6),
                                     bar.topAnchor.constraint(equalTo: backdrop.topAnchor, constant: 2), bar.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor, constant: -2)])
        ActivationPolicyController.shared.activate(.clockMove)
        w.makeKeyAndOrderFront(nil); w.makeFirstResponder(handle); resetExpiry(); module?.changed()
    }
    @objc private func done() { endMove(true) }
    @objc private func cancel() { endMove(false) }
    private func resetExpiry() {
        expiry?.invalidate()
        let t = Timer(timeInterval: 300, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.endMove(false) } }
        expiry = t; RunLoop.main.add(t, forMode: .common)
    }
    func nudge(_ dx: CGFloat, _ dy: CGFloat) {
        guard moving, let w = surface?.window else { return }
        position(CGPoint(x: w.frame.minX + dx, y: w.frame.minY + dy))
    }
    func position(_ p: CGPoint) {
        guard moving, let surface, let display = mainScreen(), display.id == surface.displayID else { return }
        let w = surface.window, b = display.screen.visibleFrame
        guard b.width > 0, b.height > 0 else { return }
        let bounds = b.insetBy(dx: 16, dy: 16)
        w.setFrameOrigin(CGPoint(x: min(max(p.x, bounds.minX), bounds.maxX - w.frame.width),
                                 y: min(max(p.y, bounds.minY), bounds.maxY - w.frame.height)))
        draftCenter = ClockCenter(x: (w.frame.midX - b.minX) / b.width, y: (w.frame.midY - b.minY) / b.height)
        resetExpiry()
    }
    func endMove(_ save: Bool) {
        guard moving else { return }
        let previous = previousApp
        module?.persistence.readPresentation()
        if save, let center = draftCenter, let display = mainScreen(), display.id == surface?.displayID {
            module?.edit { $0.center = center }
        }
        render()
        if previous?.processIdentifier != getpid(), NSApp.isActive { previous?.activate(options: []) }
    }
}
