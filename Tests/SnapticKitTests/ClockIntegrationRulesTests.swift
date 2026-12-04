import Foundation
import XCTest
@testable import SnapticKit

final class ClockIntegrationRulesTests: XCTestCase {
    func testEligibilityPrecedenceAndIdentities() throws {
        for master in [nil, false, true] as [Bool?] {
            for mode in [nil, .desktop, .widget, .both] as [ClockMode?] {
                for safe in [false, true] {
                    XCTAssertEqual(ClockConfig.eligibility(master: master, mode: mode, killed: true, safeMode: safe), .disabled)
                    let expected: ClockEligibility = master == nil ? .setup : master == false ? .off :
                        mode == nil ? .setup : safe ? .paused : mode == .desktop ? .desktopOnly : .active
                    XCTAssertEqual(ClockConfig.eligibility(master: master, mode: mode, killed: false, safeMode: safe), expected)
                }
            }
        }
        let release = try XCTUnwrap(ClockIdentity(bundleID: "app.snaptic.Snaptic"))
        let preview = try XCTUnwrap(ClockIdentity(bundleID: "org.snapticqa.ClockPreview.ClockWidget"))
        XCTAssertNotEqual(release.domain, preview.domain); XCTAssertNotEqual(release.kind, preview.kind)
        XCTAssertNil(ClockIdentity(bundleID: "other.Snaptic"))
        for route in ["://settings/widget?enable=1", "://settings/widget#enable", "://settings/widget/", "://other/widget"] {
            XCTAssertFalse(release.accepts(try XCTUnwrap(URL(string: release.scheme + route))))
        }
        XCTAssertTrue(preview.accepts(try XCTUnwrap(URL(string: "snaptic-clock-preview://settings/widget"))))
        for raw in ["{}", "{\"version\":2,\"reason\":\"active\",\"generation\":1}", "{\"version\":1,\"reason\":\"active\",\"generation\":0}"] {
            XCTAssertNil(ClockRelayValue.decode(Data(raw.utf8)))
        }
    }
    func testExplicitMasterAndHiddenMenu() throws {
        for entry in ["{}", "{\"enabled\":1}", "{\"enabled\":\"true\"}", "null"] {
            let data = Data("{\"modules\":{\"clock\":\(entry)}}".utf8)
            XCTAssertNil(ClockGrant.master(in: data))
            let m = try JSONDecoder().decode(ModulesConfig.self, from: data)
            XCTAssertFalse(m.isEnabled(.clock)); XCTAssertEqual(m.presence(.clock), .hidden)
        }
        let data = Data(#"{"modules":{"clock":{"enabled":true,"presence":"future"},"displays":{}}}"#.utf8)
        let m = try JSONDecoder().decode(ModulesConfig.self, from: data)
        XCTAssertTrue(m.isEnabled(.clock)); XCTAssertEqual(m.presence(.clock), .hidden); XCTAssertTrue(m.isEnabled(.displays))
        XCTAssertEqual(ClockGrant.master(in: data), true)
        let raw = Data(#"{"mode":"both","target":"bad","width":99,"opacity":-1}"#.utf8)
        let c = try JSONDecoder().decode(ClockConfig.self, from: raw).sanitized()
        XCTAssertNil(c.target); XCTAssertEqual(c.mode, .both); XCTAssertEqual(c.width, 0.8); XCTAssertEqual(c.opacity, 0.4)
        XCTAssertNil(try JSONDecoder().decode(ClockConfig.self, from: Data("{}".utf8)).mode)
    }
    func testInterruptedGrantsCannotRecoverWithoutConsentReceipt() {
        let modes = ClockMode.allCases
        let grants = [false,true].flatMap { on in modes.map { ClockGrant(master: on, mode: $0) } }
        for old in grants {
            for next in grants {
                var intent = ClockIntent(revision: 3, base: old, target: next)
                if !next.onlyRevokes(old) {
                    for live in [old, next, ClockGrant(master: old.master, mode: next.mode)] {
                        XCTAssertEqual(intent.recover(current: live), .hold)
                    }
                } else { XCTAssertEqual(intent.recover(current: old), .revoke) }
                intent.phase = .committed
                XCTAssertEqual(intent.recover(current: next), .finish)
                XCTAssertEqual(intent.recover(current: ClockGrant(master: nil, mode: next.mode)), .hold)
                for competing in grants where competing != next { XCTAssertEqual(intent.recover(current: competing), .hold) }
                intent.phase = .hold
                for live in grants { XCTAssertEqual(intent.recover(current: live), .hold) }
            }
        }
    }
    func testPlacementAndMinuteBoundaries() throws {
        var c = ClockConfig()
        let display = ClockRect(x: -1280, y: -350, width: 1280, height: 800)
        let usable = ClockRect(x: -1250, y: -330, width: 1250, height: 740)
        XCTAssertEqual(c.frame(visible: usable, screen: display, position: nil), ClockRect(x: -1234, y: 206.5, width: 375, height: 187.5))
        var p = ClockPosition(); p.center = ClockCenter(x: 0, y: 0); p.layout = .stacked
        XCTAssertEqual(c.frame(visible: usable, screen: display, position: p), ClockRect(x: -1234, y: -314, width: 375, height: 375))
        c.layout = .auto
        XCTAssertFalse(c.layout.stacked(on: display))
        XCTAssertTrue(c.layout.stacked(on: ClockRect(x: 0, y: 0, width: 800, height: 1280)))
        var cal = Calendar(identifier: .gregorian); cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let f = ISO8601DateFormatter()
        for (s, night) in [("2026-12-04T05:59:59Z",false),("2026-12-04T06:00:00Z",true),
                           ("2026-12-04T13:59:59Z",true),("2026-12-04T14:00:00Z",false)] {
            XCTAssertEqual(ClockTime.night(try XCTUnwrap(f.date(from: s)), calendar: cal), night)
        }
        let minutes = ClockTime.minuteDates(try XCTUnwrap(f.date(from: "2026-03-08T09:59:50Z")), calendar: cal)
        XCTAssertEqual(minutes.count, 240); XCTAssertEqual(cal.component(.hour, from: minutes[1]), 3)
        XCTAssertEqual(minutes[239].timeIntervalSince(minutes[0]), 239*60)
    }
    func testOneMoveDraftCommitsBothScreensAndNeverPersistsTemporaryMain() {
        var config = ClockConfig()
        let left = String(repeating: "a", count: 64), right = String(repeating: "b", count: 64)
        config.positions[left, default: ClockPosition()].layout = .stacked
        let original = config
        var draft = ClockMoveDraft()
        let a = ClockCenter(x: 0.2, y: 0.3), b = ClockCenter(x: 0.8, y: 0.7)
        draft.stage(a, key: left, isTemporary: false)
        draft.stage(a, key: right, isTemporary: false)
        draft.stage(b, key: right, isTemporary: false)
        draft.stage(b, key: "temporary-main", isTemporary: true)
        XCTAssertEqual(original, config)
        var committed = config
        draft.apply(to: &committed)
        XCTAssertEqual(committed.positions[left]?.center, a)
        XCTAssertEqual(committed.positions[left]?.layout, .stacked)
        XCTAssertEqual(committed.positions[right]?.center, b)
        XCTAssertNil(committed.positions["temporary-main"])
        XCTAssertEqual(draft.temporary, b)
        draft = ClockMoveDraft()
        draft.apply(to: &config)
        XCTAssertEqual(original, config)
    }
    func testPortableBackupAndSeparateLooks() throws {
        var c = ClockConfig(); c.selected = [String(repeating:"a", count:64)]; c.target = .selected; c.look.nightMode = true
        let before = try JSONEncoder().encode(c)
        let data = try XCTUnwrap(KitBackup.makeDocument(sections: [KitBackup.clockSection: before], created: "today", appVersion: "0.6.0"))
        let sections = try KitBackup.parseDocument(data).get()
        let portable = try XCTUnwrap(sections["clock"])
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: portable) as? [String: Any]).keys
        XCTAssertEqual(Set(keys), Set(ClockConfig.exportedKeys))
        let merged = try XCTUnwrap(KitBackup.merge(current: before, imported: Data(#"{"look":{"style":"solid"}}"#.utf8), section: "clock"))
        let saved = try JSONDecoder().decode(ClockConfig.self, from: merged)
        XCTAssertEqual(saved.target, .selected); XCTAssertEqual(saved.selected, c.selected)
        XCTAssertTrue(saved.look.nightMode); XCTAssertEqual(saved.look.style, .solid)
    }
}
