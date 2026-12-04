import Foundation

/// Only the two grants travel through the crash journal; appearance and display identities never do.
package struct ClockGrant: Codable, Equatable {
    package var master: Bool?
    package var mode: ClockMode?
    package init(master: Bool?, mode: ClockMode?) { self.master = master; self.mode = mode }

    package static func master(in data: Data?) -> Bool? {
        struct Envelope: Decodable {
            struct Modules: Decodable {
                struct Entry: Decodable { let enabled: Bool }
                let clock: Entry
            }
            let modules: Modules
        }
        guard let data, data.count <= 4 * 1024 * 1024 else { return nil }
        return (try? JSONDecoder().decode(Envelope.self, from: data))?.modules.clock.enabled
    }

    private var surfaces: Set<String> {
        guard master == true, let mode else { return [] }
        return Set([mode.hasDesktop ? "desktop" : nil, mode.hasWidget ? "widget" : nil].compactMap { $0 })
    }
    package func onlyRevokes(_ base: Self) -> Bool { surfaces.isSubset(of: base.surfaces) }
}

package struct ClockIntent: Codable, Equatable {
    package enum Phase: String, Codable { case prepared, committed, hold }
    package var version = 1
    package var revision: Int
    package var base: ClockGrant
    package var target: ClockGrant
    package var phase: Phase = .prepared
    package init(revision: Int, base: ClockGrant, target: ClockGrant) {
        self.revision = revision; self.base = base; self.target = target
    }

    package enum Recovery: Equatable { case finish, revoke, hold }
    package func recover(current: ClockGrant) -> Recovery {
        guard version == 1, revision > 0, phase != .hold, target.master != nil, target.mode != nil else { return .hold }
        if phase == .committed { return current == target ? .finish : .hold }
        let prefix = ClockGrant(master: base.master, mode: target.mode)
        guard current == base || current == prefix || current == target,
              target.onlyRevokes(base), target.onlyRevokes(current) else { return .hold }
        return .revoke
    }
}
