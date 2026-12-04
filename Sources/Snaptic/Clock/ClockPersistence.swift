import Foundation
import WidgetKit
import SnapticKit

/// Owned for the host's lifetime. A stopped desktop module does not own widget eligibility.
@MainActor final class ClockPersistence {
    struct Policy: Codable {
        var version = 1
        var sharing: ClockSharing
        var allowed: Set<String> = []
        var salt: Data
        static func initial(_ sharing: ClockSharing) -> Self {
            var rng = SystemRandomNumberGenerator()
            return Self(sharing: sharing, salt: Data((0..<32).map { _ in UInt8.random(in: 0...255, using: &rng) }))
        }
    }
    let identity: ClockIdentity?
    private let domain = ConfigStore<ClockConfig>.persistentDomainName
    private static let marker = "SnapticClockInitialized"
    private static let intent = "SnapticClockIntentV1"
    static let policyKey = "SnapticClockPresentationV1"
    private let first: Bool
    private let priorDamage: Bool
    private(set) var policy: Policy
    private(set) var error: String?
    private(set) var reason = ClockEligibility.setup
    private(set) var grant = ClockGrant(master: nil, mode: nil)
    private(set) var holding = false
    private var policyFailure = false
    private var reload: DispatchWorkItem?
    private var modules: ConfigStore<ModulesConfig>?
    private var config: ConfigStore<ClockConfig>?
    private var killed = false, safe = false

    init(prior: [String: Any]?, fresh: Bool) {
        let testing = ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--selftest") }
        identity = testing ? nil : ClockIdentity(bundleID: Bundle.main.bundleIdentifier)
        let knownOld = (prior?[ModuleHost.lastRunVersionKey] as? String).flatMap(Int.init).map { $0 > 0 && $0 < 600 } == true
        let clean = prior?[Self.marker] == nil && prior?[ClockConfig.key] == nil && prior?[Self.intent] == nil
        first = clean && (fresh || knownOld)
        priorDamage = !first && (ClockGrant.master(in: prior?[ModuleHost.modulesKey] as? Data) == nil ||
            Self.decodeConfig(prior?[ClockConfig.key] as? Data)?.mode == nil)
        if let saved = Self.decodePolicy(prior?[Self.policyKey] as? Data) { policy = saved }
        else {
            policy = .initial(first && prior?[Self.policyKey] == nil ? .normal : .hideAll)
            policyFailure = !first || prior?[Self.policyKey] != nil
        }
    }

    nonisolated static func decodePolicy(_ data: Data?) -> Policy? {
        guard let data, data.count < 16384, let p = try? JSONDecoder().decode(Policy.self, from: data),
              p.version == 1, p.salt.count == 32, p.allowed.count <= 64,
              p.allowed.allSatisfy({ $0.count == 64 && $0.allSatisfy { "0123456789abcdef".contains($0) } }) else { return nil }
        return p
    }
    static func decodeConfig(_ bytes: Data?) -> ClockConfig? {
        guard let bytes, bytes.count <= ConfigStore<ClockConfig>.maxStoredBytes else { return nil }
        return (try? JSONDecoder().decode(ClockConfig.self, from: bytes))?.sanitized()
    }
    func initializeIfNeeded(modules: ConfigStore<ModulesConfig>, config: ConfigStore<ClockConfig>) {
        self.modules = modules; self.config = config
        if first {
            var m = modules.value; m.setEnabled(false, for: .clock)
            guard remember(policy), config.writeVerified(ClockConfig()), modules.writeVerified(m),
                  put(Self.marker, bytes: Data([1])) else { fail(); return }
        } else {
            if !policyFailure, read(Self.marker) == nil, !put(Self.marker, bytes: Data([1])) { fail(); return }
            if priorDamage { hold() }
        }
        if policyFailure { error = L("Clock’s saved sharing choice could not be read. The desktop stays hidden until you choose a sharing setting.") }
    }

    func launch(killed: Bool, safe: Bool) { self.killed = killed; self.safe = safe; reconcile() }

    private func read(_ key: String, domain d: String? = nil) -> Any? {
        let name = (d ?? domain) as CFString
        guard CFPreferencesSynchronize(name, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else { return nil }
        return CFPreferencesCopyValue(key as CFString, name, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    private func put(_ key: String, bytes: Data?, domain d: String? = nil) -> Bool {
        let name = (d ?? domain) as CFString
        CFPreferencesSetValue(key as CFString, bytes as CFData?, name, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard CFPreferencesSynchronize(name, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else { return false }
        let actual = CFPreferencesCopyValue(key as CFString, name, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return bytes == nil ? actual == nil : actual as? Data == bytes
    }
    private func save<T: Encodable>(_ value: T, key: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return put(key, bytes: data)
    }
    func remember(_ p: Policy) -> Bool {
        guard save(p, key: Self.policyKey) else {
            policy.sharing = .hideAll; policyFailure = true
            error = L("Sharing settings weren’t saved. Clock is hidden for this session; retry before relaunching.")
            return false
        }
        policy = p; policyFailure = false; error = nil
        return true
    }
    /// Never admit a cached allowlist after an externally deleted or malformed local policy.
    func readPresentation(invalid: Bool = false) {
        guard !invalid, let saved = Self.decodePolicy(read(Self.policyKey) as? Data) else {
            policy.sharing = .hideAll; policy.allowed = []; policyFailure = true
            error = L("Sharing settings need repair. Choose a sharing setting to resume.")
            return
        }
        if !policyFailure { policy = saved }
    }

    private func canonical() -> ClockGrant {
        ClockGrant(master: ClockGrant.master(in: read(ModuleHost.modulesKey) as? Data),
                   mode: Self.decodeConfig(read(ClockConfig.key) as? Data)?.mode)
    }
    private func relay() -> ClockRelayValue? {
        guard let id = identity else { return nil }
        return ClockRelayValue.decode(read("eligibility", domain: id.domain) as? Data)
    }
    private func publish(_ next: ClockEligibility, notify: Bool = true) -> Bool {
        let old = relay()
        if let id = identity, old?.reason != next {
            guard (old?.generation ?? 0) < Int.max,
                  let bytes = try? JSONEncoder().encode(ClockRelayValue(generation: (old?.generation ?? 0) + 1, reason: next)),
                  put("eligibility", bytes: bytes, domain: id.domain) else { return false }
            if notify { requestRefresh() }
        }
        reason = next
        return true
    }
    func requestRefresh() {
        guard let id = identity else { return }
        reload?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.reload = nil; WidgetCenter.shared.reloadTimelines(ofKind: id.kind) }
        }
        reload = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: item)
    }
    func finishRefresh() {
        if let reload, !reload.isCancelled { reload.perform(); reload.cancel() }
        reload = nil
    }
    private func effective(_ g: ClockGrant) -> ClockEligibility {
        ClockConfig.eligibility(master: g.master, mode: g.mode, killed: killed, safeMode: safe)
    }
    private func fail() {
        holding = true; reason = .setup
        error = L("Clock couldn’t verify its saved state. The previous widget state may still be visible.")
        _ = publish(killed ? .disabled : .setup)
    }
    func hold() {
        var journal = ClockIntent(revision: 1, base: canonical(), target: canonical()); journal.phase = .hold
        _ = save(journal, key: Self.intent)
        fail()
    }
    func reconcile() {
        grant = canonical()
        if let raw = read(Self.intent) {
            guard let data = raw as? Data, data.count <= 2048, let journal = try? JSONDecoder().decode(ClockIntent.self, from: data) else { hold(); return }
            let revision = (read("SnapticClockRevision") as? Data).flatMap { try? JSONDecoder().decode(Int.self, from: $0) }
            guard journal.phase != .hold, journal.revision == revision else { fail(); return }
            switch journal.recover(current: grant) {
            case .hold: fail(); return
            case .finish:
                guard publish(effective(grant)), put(Self.intent, bytes: nil) else { fail(); return }
            case .revoke:
                guard let config, let modules, let enabled = journal.target.master else { hold(); return }
                var c = config.value, m = modules.value; c.mode = journal.target.mode; m.setEnabled(enabled, for: .clock)
                _ = commit(modules: m, config: c, explicitRepair: true)
                return
            }
        }
        guard grant.master != nil, grant.mode != nil else { hold(); return }
        holding = false
        if !policyFailure { error = nil }
        if !publish(effective(grant)) { fail() }
    }
    @discardableResult func commit(modules m: ModulesConfig, config c: ClockConfig, explicitRepair: Bool = false) -> Bool {
        guard let modules, let config else { return false }
        let before = canonical(), next = ClockGrant(master: m.modules[.clock]?.enabled, mode: c.mode)
        guard next.master != nil, next.mode != nil, (!holding && before.master != nil && before.mode != nil) || explicitRepair else { return false }
        if !explicitRepair && before != grant { reconcile(); return false }
        if next == before && !holding && !explicitRepair {
            guard (c == config.value || config.writeVerified(c)),
                  (m == modules.value || modules.writeVerified(m)), canonical() == next else { hold(); return false }
            return true
        }
        guard let revision = nextRevision() else { fail(); return false }
        var journal = ClockIntent(revision: revision, base: before, target: next)
        guard save(journal, key: Self.intent), publish(.setup, notify: false), canonical() == before,
              config.writeVerified(c), canonical() == ClockGrant(master: before.master, mode: next.mode),
              modules.writeVerified(m), canonical() == next else { fail(); return false }
        journal.phase = .committed
        guard save(journal, key: Self.intent), canonical() == next, publish(effective(next)),
              put(Self.intent, bytes: nil) else { fail(); return false }
        holding = false; grant = next
        if !policyFailure { error = nil }
        requestRefresh()
        return true
    }
    private func nextRevision() -> Int? {
        let last = (read("SnapticClockRevision") as? Data).flatMap { try? JSONDecoder().decode(Int.self, from: $0) } ?? 0
        guard last >= 0, last < Int.max, save(last + 1, key: "SnapticClockRevision") else { return nil }
        return last + 1
    }
}
