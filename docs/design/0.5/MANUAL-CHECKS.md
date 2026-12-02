# Snaptic 0.5 manual checks

The hands-on checks for Dock Previews and the Window Switcher changes (PLAN §7), plus the S0 rows and launch checks
that S0 left for the owner. The original release plan called for every **B** (Blocker) row to pass on Apple silicon with macOS 27.2
and, where **V** is marked, on Apple silicon with macOS 26. Intel Macs stay on 0.4.0.

**0.5.0 release decision (2026-12-02):** The owner made the eight-hour soak (S0-31) optional and
authorized shipping with the coverage recorded here. Pending rows stay pending. In particular, the Tahoe
guest never entered system sleep, so recovery on wake is still unverified. CI, signing, notarization and
the signed update feed are still required.

**VM acceptance (2026-12-02):** A check that passes in an Apple silicon macOS VM counts for the OS tested.
No physical repeat is required. Record the installed build, the input or event, and the observed result.
If the guest cannot produce a required event, or the run misses part of a check, that part remains open.

**Status:** Pending = not yet run or incomplete · Pass · Fail (with a note, and a PLAN §R4 row if it changes the plan) · N/A.
Record the OS build and the date in the Notes column. The automated coverage listed under "Already covered" checks
the logic only; it doesn't replace the row.

**Apple silicon release rehearsal (2026-12-01, macOS 27.2.1 / 26B131):** the ZIP and disk image contained the
arm64 app with a 26.0 minimum. Sparkle 2.10.0 generated the signed feed from that archive; the parser shipped in
0.4.0 accepted it on this Mac. With simulated host inputs, its resolver excluded native Intel on 26.0 and 26.7,
and the OS check excluded Sonoma and Sequoia on Apple silicon. The release checks rejected an Intel or universal
app and nine re-signed feeds with missing, misplaced, duplicate or incorrect requirements. This verifies the
package and updater rules. The separate Tahoe desktop results are recorded below.

**Tahoe desktop (2026-12-01, macOS 26.6.2 / 25G83):** Terminal Mac guest `VirtualMac2,1`, arm64, on
Mac16,7. In the same guest account, the published 0.4.0 (400) and local 0.5.0 (500, `a1dbd62`) were
installed from their disk images into `/Applications`. Hidden Icons kept its 30-second delay across the
upgrade. Clicking its arrow hid the sample app's QA menu bar item; clicking again brought it back.
For the upgrade card, privacy resets and downgrade, see M30. This was a local replacement, not a Sparkle
delivery test. With the installed candidate reselected in Privacy & Security, Snaptic itself showed both
Accessibility and Screen Recording as Allowed. Tahoe's Screen Recording **Quit & Reopen** failed: Snaptic's
startup alert named `MallocNanoZone` and `MallocSpaceEfficient`. Opening the same copy from Finder worked.

**Tahoe fixes (2026-12-01, same guest, `349d717`):** the installed arm64 executable's SHA-256 begins
`89b15cc519955cd1`. M4 and all eight M16 cases passed on it. Screen Recording’s **Quit & Reopen**
launched this copy with both allocator settings equal to 1; the picker and Dock cards then worked.
Six ordinary Dock key-tap engage/disengage cycles also left Escape working. The 2,370 local tests,
strict lint and app build passed. The [overnight guest run](#tahoe-stability-run) retained the same
process and showed a Finder thumbnail afterward, but gaps in sampling leave S0-31 incomplete.

**Chooser and next candidate (`9d7dfdf`):** an isolated UI test on the same Tahoe guest opened the real
onboarding and General views with fresh test settings. Before the fix, all five onboarding rows displayed
Window Switcher. Afterward all five modules fit in the window and each tested switch changed only its own
setting (M29). The packaged executable with this additional UI fix is
`db0a43d68e44fba1ce3ddfc373f5d50ee20753489d23fa7ca8a4864213a09592`. Its ad hoc disk image
was mounted read-only and the app's signature, hash, arm64 architecture and 26.0 minimum were verified.
The full 2,370-test suite and strict lint passed on this source. A fresh Sparkle release rehearsal produced
a signed feed item requiring arm64 and macOS 26.0, and rejected nine incorrectly constrained, validly signed items.
On December 2 this package was installed in the Tahoe VM. With a clean Snaptic profile, setup completed
with Dock Previews as the only enabled module (M29, M44). Both Dock menu gestures passed on the installed
copy (M36). The overnight sampler ran on the earlier executable; there is no eight-hour result for this package.

Local verification of the earlier universal candidate on macOS 27.2.1 (2026-11-30): 2,360 tests and strict lint passed.
Both executable slices and the bundle declared 26.0. Sparkle 2.10.0’s version comparator, using the minimum
from a signed rehearsal feed, excluded 14.7.8 and 15.7 and accepted 26.0, 26.7 and 27.2.1. These were
version comparisons on one Mac. CI also runs launch and controls self-tests and the control-server test;
check CI on the commit proposed for release.

## Release sessions

**Visible preview session (about 25 minutes on an unlocked Mac or guest).** Use an app with disposable windows.
Use an input device or a guest input tool that can hold the primary button at a fixed position.
Save the Dock settings and live tile list before this session and follow
the [Block 3 restore procedure](STEP0-NOTES.md#owner-session) afterwards.

1. Hover until the app's cards appear. Right-click its tile, close the Dock menu without moving off the tile,
   and wait longer than the configured preview delay. The cards must stay hidden until the pointer leaves
   and re-enters. Repeat with a primary-button hold of at least half a second (S0-25, M36).
2. Restart the Dock once, hover the same app as soon as its tile returns, and time from restart to **visible
   cards** (M8: at most 2 s). The ten observer re-attachments already passed; a counter alone cannot pass M8.
3. Follow the remaining Block 3 pointer trials: left and right Dock, magnification at 128, both auto-hide
   modifiers, the timed hover sweep and 20 diagonals. Record whether the panel stays anchored and whether the
   same app's far card remains reachable (S0-2/7/14/21, M7/M11/M12).

The [headed session on `88965d0`](STEP0-NOTES.md#headed-dock-checks-on-88965d0) found missed animated reveals and magnified far-card crossings. The [retest on `1b93a42`](STEP0-NOTES.md#dock-reveal-and-far-card-retest) records the results on macOS 27.2.1; the macOS 26 column still needs its own session.

Use the same setups for the rest of the checks. Record results in the tables below, with the source commit,
OS build, date, and what the tester actually saw or measured. A row stays pending if only one part passed.

| Setup | Manual rows to run together |
|---|---|
| Dock pointer, panel, keys and actions on disposable windows | M7, M8, M11, M12, M15, M17, M23, M24, M25, M36, M37, M40, M41, M42 |
| Window Switcher, multiple windows, Spaces, full screen and displays | M1, M2, M4, M5, M6, M13, M14, M16, M19, M20, M32, M45 |
| Accessibility, privacy, screen sharing and appearance | M18, M22, M26, M38, M39, M46, M48 |
| Isolated test account: setup, upgrade/downgrade, settings, CLI, Safe Mode and DEBUG recovery drills | M27, M28, M29, M30, M31, M33, M34, M35, M43, M44, M47 |
| Sleep, lock, wake, repeated enables, stalled apps and idle performance | M3, M9, M10, M21, M49, M50 |

Use the [owner session](STEP0-NOTES.md#owner-session) for the S0 and hardware checks. The macOS 14 and 15
app-compatibility runs are **N/A (retired)** for 0.5. Their applicable scenarios are pending on macOS 26.

| Platform check | Status | Evidence and open coverage |
|---|---|---|
| Apple silicon on macOS 26 | Partial — M4, M16, M29, M30, M36 and M44 pass | 26.6.2 (25G83): the upgrade/downgrade, Hidden Icons hide/show and first-click delivery passed. The switcher gave Command-Tab back to macOS and raised the selected window across Spaces. The final package passed first-run setup, right-click and long-press Dock menu dismissal, and the Dock-only permission menu. Other **V** checks remain open. |
| Packaged app and updater | Local pass; CI required | Snaptic’s executable must contain only arm64; it and the bundle must require 26.0. The signed Sparkle item must require arm64 and macOS 26.0, with no upper OS limit. The verifier must reject an item missing either requirement. |

During normal use and the M49 idle comparison, record starting and ending **Observer rebuilds**, **Re-attaches**
and idle wake-ups. Repeat with one Dock preference change and note the time. This distinguishes activity seen
during preference changes from activity that persists at rest. Investigate a persistent burst before sign-off.

For an optional S0-31 run, use the candidate containing the chooser fix somewhere the macOS instance running Snaptic
can enter and leave system sleep. Collect eight hours of samples, account for the planned sleep with
timestamps on that system, stall the disposable app across sleep, and capture the starting and ending
diagnostics and a visible preview at the end. The current Tahoe guest did not deliver a system sleep/wake event.

For the authorized 0.5.0 release, once CI passes, merge the reviewed candidate and tag the resulting commit on
`main` as `v0.5.0`.
The release workflow signs, notarizes, verifies and attests the build; its `release` and `appcast` environments
require owner approval. After publication, confirm a 0.4.0 install on Apple silicon with macOS 26 or later sees and installs the signed update.

## Before the checks

Both self-tests need the running Snaptic quit, and a token file like CI's:

```bash
dir=$(mktemp -d); token=$(od -An -N30 -tx1 /dev/urandom | tr -d ' \n')
printf '%s\n' "$token" > "$dir/token"; chmod 600 "$dir/token"
# On macOS 26 the private capture is gated; the rest of the window lookups must still succeed.
expect=available
if [ "$(sw_vers -productVersion | cut -d. -f1)" = 26 ]; then expect=availableExceptCapture; fi
SNAPTIC_SELFTEST_TOKEN="$token" SNAPTIC_SELFTEST_EXPECT_WINDOWS_API="$expect" \
  .build/debug/Snaptic --selftest-launch "$dir/token"
SNAPTIC_SELFTEST_TOKEN="$token" .build/debug/Snaptic --selftest-controls "$dir/token"
```

| # | Check | B | Status | Notes |
|---|---|---|---|---|
| L1 | `--selftest-launch` prints “5 modules, 0 running”, the window symbol lines with the expected states for the OS, and the poison path `ok` | B | Pass | macOS 27.2 (26B123), 2026-11-14, at 1dce2c1: all 12 window symbol lines `available`, both poison paths `ok`, the icons shim `available`, Dock Safe Mode `paused` with nothing live. Recorded in STEP0-NOTES |
| L2 | `--selftest-controls` prints “3 Dock verbs, 20 command lines in Safe Mode, 10 rows” and no `selftest: dock verbs:` problem | B | Pass | macOS 27.2 (26B123), 2026-11-14, at 1dce2c1: the Dock line as expected, no problem lines, exit 0 |
| S0-15 | Team ids for DockDoor, DockDoor Pro, HyperDock, Dock Mate and DockView 2: download each into its own new, empty folder and run `codesign -dv --verbose=2` on the `.app` without opening it. Then fill `KnownDockTools` and STEP0-NOTES' S0-15 table | | Pending | None is installed on this Mac; until then K1 matches by bundle id only |
| S0-32 | DockDoor as a black box, best in a separate macOS account: read every setting's default from its Settings UI, quit and remove it. Check each DockDoor value in the guide's Switching from DockDoor table | | Pending | The table was written from the plan only (D1). Its source is never opened |
| PC-3 | Minimize and restore freshness | | Decided A | 2026-11-30: count the 0.5 s notification bound from animation completion. The notification refreshes the list; no healthy-app window polling. |
| PC-5 | Two running copies at one URL | | Decided A | 2026-11-30: running tiles in Dock order map to copies in launch order. An unresolved duplicate does not target either process. |
| PC-6 | CG-only window incorrectly labelled as being on another Space | | Decided (a) | 2026-11-30: exclude ordered-out windows proved to be on current Spaces by single-Space on-screen windows. The Block 4 real other-Space check remains. |
| PC-7 | A diagonal that starts as a flat slide | | Decided A | 2026-11-30: keep immediate tile switching. Accept the documented flat-start miss; no 60 ms dwell. |

## S0 rows carried to R (STEP0-NOTES)

Run them as STEP0-NOTES' **Owner session** lays out, Blocks 1–6 on this Mac (about 2 h 50 min) and Block 7
elsewhere. Each block ends with its own restore. The full steps are in its **Carried forward** table.

2026-11-30, macOS 27.2.1 (26B131), installed release with the changes in `931d7b2`: the folder/link and ten observer restarts passed.
The [November measurements](STEP0-NOTES.md#block-3-on-macos-2721) covered the Dock at rest. The [December session](STEP0-NOTES.md#headed-dock-checks-on-88965d0) measured the visible panel with pointer input.

| # | What it needs | Gates | B | Status | Notes |
|---|---|---|---|---|---|
| S0-1 | (a) the 26 leg; (b) a folder and a web link in the Dock | R for (a) | B | Pending | (b) **Pass**, 27.2.1: the folder had a file URL; the web link had the URL-item subrole and no AX URL value. Neither was a running app. (a) still needs 26. |
| S0-2 | Hover with the Dock bottom, left and right, magnification, auto-hide, two copies of one app, a translocated app. 26 leg | R for 26 | B | Pending | 27.2.1: fixture windows appeared on all three edges; 20/20 magnified tiles notified within 8.1 ms. Animated reveal passed on `1b93a42` (S0-7). Translocation and macOS 26 remain; the two-copy decision is PC-5. |
| S0-3 | `killall Dock` ×10, sleep, lock, fast user switching, display changes | R | B | Pending | Restart leg **Pass**, 27.2.1: Snaptic reported attached to all 10 replacement processes within 1.7 s each; no silent reattaches. Sleep, lock, user switching and display changes remain. |
| S0-4 | Our window on another Space and full screen; a 5K display; no Screen Recording. 26 leg | R for 26 | B | Pending | |
| S0-5 | (a) a probe tile in Mission Control or App Exposé; (b) a symbolic hotkey round trip across a logout. 26 leg | R for 26 | B | Pending | (a) on macOS 27.2, 2026-11-14: **Fail** for the plan's `.managed` window (a tile in Mission Control, and in App Exposé with Snaptic frontmost); fixed by PC-4 (`.transient`), which passes both (App Exposé retest 2026-11-17). Left: (b), and the 26 leg (Mission Control and App Exposé too). Details in STEP0-NOTES |
| S0-6 | A test panel over the Dock, a full-screen app's Dock and two Spaces; focus never moves | R | B | Pending | macOS 27.2, 2026-11-18: over the Dock, `.statusBar` (25) is above the Dock's window and its name label and below its menu (101), and focus never moved (**Pass**). Left: a full-screen app's Dock and two Spaces (Block 4); Known limitations text if focus moves there |
| S0-7 | Auto-hide delays and `largesize` 128 | R | B | Pass | 2026-12-01, 27.2.1 (26B131), `1b93a42`: 13/13 reveals with modifier 0.15 and 5/5 with modifier 0 showed the six-window app; delay 0, magnification 128. Before the fix, three of five animated reveals showed no panel. |
| S0-8 | 10 min idle (the display sleeps), then 50 raises | R | B | Pending | |
| S0-9 | A listen-only mouse tap; 200 Dock clicks; Secure Event Input; windowless apps' reopen | R | | Pending | macOS 27.2, 2026-11-18: 210 clicks (plain, under load, Secure Event Input), 0 wrong-app hides and no flicker (**Pass**); activation order recorded for K3 (the Dock activates on the mouse-up). Left: Safari, Terminal and Finder reopen, and the TCC service (this host has both grants), which `Permission.inputMonitoring` and a Known limitations text wait on |
| S0-10 | Minimized, hidden, other-Space, full-screen and tabbed windows per app class; recapture after wake; Sidecar | R | B | Pending | macOS 27.2, 2026-11-17: minimized, hidden, tabs (Finder, Terminal) and odd apps recorded. Found and fixed: minimized or hidden AppKit windows report `AXDialog`, and the Dock dropped an untitled one (PLAN §R4). PC-6(a) adopted; confirm the real other-Space case in Block 4. Left: other Space and full screen (Block 4), recapture after wake (Block 6), Sidecar |
| S0-11 | Stage Manager with two stages | R | | Pending | |
| S0-12 | The Dock on the 2x display; the built-in display above the main one | R | B | Pending | macOS 27.2, 2026-11-17: the Dock on the built-in 2x display converts to the right screen and back (**Pass**). Left: the display-above leg (Block 4) |
| S0-13 | Mission Control, App Exposé, Launchpad, Spotlight and Stage Manager while hovering | R | B | Pending | |
| S0-14 | 20 icons in 2 s; reads during Mission Control, a bounce and magnification | R | B | Pass | 27.2: the November traversal, Mission Control, App Exposé and bounce passed. On 27.2.1, 88965d0, magnified: 20/20 in 1.89 s; selection-read p95 2.14 ms, harness main-loop maximum lateness 1.94 ms. The separate 5 s stalled-app test remains under M10/S0-23. |
| S0-16 | VoiceOver through the Dock and into the panel | R | | Pending | |
| S0-17 | Run every probe 1,000 times on 26; check for side effects | R | B | Pending | |
| S0-18 | Owner pids without Screen Recording | R | B | Pending | |
| S0-19 | Indicators, reminders or alerts during 50 captures per path | R | B | **Pass** | macOS 27.2 (26B123), 2026-11-14: no reminder, alert or notification on either path, so the thumbnails default stays as it is. The screen-recording indicator shows on both, so neither path is quieter and the order stays. Known limitations gained its sentence. Details in STEP0-NOTES |
| S0-20 | Taps: focus return, ⌥⇥ with both taps, a 30 s Accessibility revoke | R | B | Pending | macOS 27.2, 2026-11-18: (a) a key panel gets keys and focus returns, but becoming key activates the app, so the keys tap stays; (b) **Pass**: arrows reach the switcher while the Dock keys tap stands aside, as built. Left: (c) (Block 5) |
| S0-21 | 20 diagonal moves to the far card, magnification off and on | R | | Pass (PC-7) | Without magnification: 19/20 on 27.2, with the flat start accepted in PC-7. With magnification at 128: 9/20 on `88965d0`, then **20/20** on `1b93a42` (27.2.1, 26B131, 2026-12-01). Each arrival hit the original app’s far card in its original frame. |
| S0-22 | The pointer on an app's icon while it quits | R | | Pass | macOS 27.2, 2026-11-18: the quit tile shrinks in place over about 540 ms, the tiles after it move half a tile, and the Dock sends no new selection while the pointer is still; `appTerminated` and the 8-pt lockout cover it |
| S0-23 | Reads without Screen Recording; an untitled other-Space window; a 50–100 window app | R | B | Pending | |
| S0-24 | Whether a `.none` panel appears in a screen share. 26 leg | R for 26 | | Pass | 27.2, 2026-11-18: SCK and `screencapture` omitted the test panel but captured the read-only control. 26.6.2 (25G83), 2026-12-01, `349d717`: the local VM viewer showed Finder's real thumbnail and the protected fixture's two cards. Safari’s receiving WebRTC peer showed the guest screen and the Dock labels but neither panel. This is the screen-share check; M38’s QuickTime/minimized-window check on 27 is separate. |
| S0-25 | Right-click, long-press, a frontmost click and a drag with the panel up | R | B | Pending | 27.2.1 (26B131), `1b93a42`: right-click hid the panel through dismissal until re-entry. Tahoe 26.6.2 (25G83), 2026-12-02, `9d7dfdf`: both right-click and a stationary 2.704 s primary hold passed (M36). The frontmost-click and drag cases remain open, as does the unobserved macOS 27 hold. |
| S0-26 | Window notifications from Safari, a Chromium browser, an Electron app, Finder and Terminal | R | B | Pass (PC-3) | 27.2, 2026-11-17: all five notifications delivered. Minimize/restore were 546–631 ms from the action, at animation completion; the owner accepted that timing reference on 2026-11-30. |
| S0-27 | 10 raises of other apps' windows, one on another Space | R | | Pending | macOS 27.2, 2026-11-18: 30 of 30 raises from the non-activating panel, 10 each with activate, `yieldActivation` + `activateFrom`, and `AXFrontmost` (**Pass**). Left: another Space (Block 4) |
| S0-28 | A 1 kHz mouse over the panel | R | | Pending | Needs the hardware |
| S0-29 | One `SLPSPostEventRecordTo` raise with Accessibility off | R | B | Pending | |
| S0-30 | A card click on 27.2 and on 26.3+ | R | B | Pass | 27.2, 2026-11-18: the first click acted. On 26.6.2 (25G83), 2026-12-01, `a1dbd62`: with Terminal frontmost, one click restored minimized Pine and one click raised Slate from the hidden fixture. Actions were guest-generated; the native VM viewer showed the actual cards. See M16 for the separate question of which Space comes forward. |
| S0-31 | Optional 8 h soak: sleep and wake, light and dark, a display change, a screen share, full screen in and out, an app hung across sleep | — | | Pending | The [Tahoe guest run](#tahoe-stability-run) on `349d717` had four long sampling gaps and no observed guest sleep/wake. No eight-hour run of `9d7dfdf` with the fixture stalled across system sleep has been observed. The superseded `a1dbd62` run ended after 57 samples and is not credited. |

### Tahoe stability run

On December 2, 2026, the Tahoe 26.6.2 (25G83) guest sampled `349d717` from **04:49:37 to 14:09:51 UTC**.
All 109 readings matched PID 5410, its start time and its executable path. The installed executable’s SHA-256 at review
matched the startup record: `89b15cc519955cd1e476a5ecec9d4113440135fd405b5e3d8662f88a0611e560`.
Neither the user nor system DiagnosticReports folder had a new Snaptic crash or hang report.

The last sample arrived 1 h 20 min after the eight-hour deadline (12:49:37 UTC). Four gaps exceeded 90 s:
4,228, 8,020, 7,642 and 7,479 s. The host power log recorded sleep and dark wakes during each gap; the
guest power log showed no system sleep or wake transition. The 9 h 20 min between first and last readings
does not establish eight hours of continuously sampled operation.

During the run, Finder previews worked in light and dark appearance, the guest entered and exited full screen,
its resolution went from 1280×800 to 800×600 and back, and Safari’s local screen share decoded 1,083 frames.
At 14:45 UTC, after sampling ended, the native VM viewer showed Finder’s **Applications** thumbnail.
The report copied at 14:46 UTC, before toggling Dock Previews, still showed 0 re-attaches and 0 silent
re-attaches. Observer rebuilds went from 4 to 13, shows from 19 to 27, and the last hover-to-show from
27 to 36 ms. These are early and review-time readings; they do not identify when the rebuilds occurred.

## M1–M50

| # | Check | B | V | 27.2 | 26 | Already covered | Notes |
|---|---|---|---|---|---|---|---|
| M1 | Switcher with Dock Previews off: ⌥⇥, ⌥\`, search and actions unchanged. Thumbnails as §4.23 describes. Nothing registered beyond today's set (M32). A launch with thumbnails off makes no private capture, the probe included; diagnostics show `hwCapture: notProbed` | B | V | Pending | Pending | CI `--selftest-launch`, `WindowSymbolContractTests` | |
| M2 | Switcher and Dock Previews on together; turn either off; the other keeps working | B | V | Pending | Pending | `WindowLeaseLedgerTests` | |
| M3 | Lock, display sleep, system sleep, fast user switching and revoking Screen Recording each purge thumbnails in both modules | B | V | Pending | Pending | `WindowLeaseLedgerTests` | |
| M4 | ⌘⇥ takeover still works; `Windows.disable.symbolicHotKeys` gives ⌘⇥ back to macOS | B | V | Pending | Pass | | 26.6.2 (25G83), 2026-12-01: on `a1dbd62` the switcher still consumed Command-Tab with the override on. On `349d717`, Command-Tab opened Snaptic’s five-window picker and Return brought Pine forward. With the override on, both Command-Tab and Shift-Command-Tab opened Apple’s app strip. Restored Option-Tab, switch-on-release and the absent override. |
| M5 | Switcher: minimized and other-Space windows have thumbnails, or the last-seen one with the badge | B | V | Pending | Pending | `ThumbnailIndexTests` | |
| M6 | `Windows.disable.hwCapture`: last-seen, then the icon | B | | Pending | N/A | | |
| M7 | Hover shows previews after the delay; moving along the Dock swaps at once | B | V | Pass | Pending | `DockPreviewPolicyTests` | 2026-12-01, 27.2.1 (26B131), `1b93a42`: ordinary hover and all 18 auto-hide reveals showed the fixture. Six sideways switches between the six- and two-window apps updated the cards within 70–112 ms each, below the 200 ms first-hover delay. |
| M8 | `killall Dock` while on: previews work again within 2 s | B | V | Pass | Pending | `DockReaderRulesTests` | 27.2.1 (26B131), 2026-12-01, 88965d0: replacement Dock tile at 816 ms; the selected fixture’s six-window panel was on screen above 90% opacity at 1,259 ms from SIGTERM. |
| M9 | Sleep and wake ×5, lock and unlock, fast user switching: previews keep working | B | V | Pending | Pending | | |
| M10 | An app that stalls AX: other apps' previews are unaffected; that app shows titles | B | | Pending | N/A | | A 5 s stall keeps the main thread under 16 ms; record the S0-23 p95 |
| M11 | Bottom, left and right Dock, magnification on: positions correct; magnified, the panel doesn't move | B | V | Pending | Pending | `DockGeometryTests` | 27.2.1 (26B131), 2026-12-01, 88965d0: visual placement passed on all three edges at 128; the window frame stayed fixed on the icon and inside the panel. The headed session records live bounds; per-side Snaptic diagnostic reports were not captured. |
| M12 | Auto-hidden Dock: the panel stays while the pointer is in it and hides with the Dock otherwise; the panel doesn't move while magnified | B | V | Pass | Pending | `DockPreviewPolicyTests`, `DockGeometryTests` | 2026-12-01, 27.2.1 (26B131), `1b93a42`: all 16 entries into a panel kept its frame and card as the Dock retracted. Two direct exits from the tile also dismissed the preview with the Dock. |
| M13 | Dock on a second display; mixed Retina and non-Retina | B | | Pending | N/A | `DockGeometryTests` | Thumbnails use each display's scale (A5) |
| M14 | Full-screen app: the Dock's previews appear over it | B | | Pending | N/A | | |
| M15 | Never stuck: leave fast in every direction, scroll away, ⌘⇥ away, Mission Control | B | V | Pending | Pending | `DockPreviewPolicyTests` | |
| M16 | Click raises minimized, hidden, other-Space and full-screen windows; again with `Windows.disable.raise` on (other Space only activates the app) | B | V | Pending | Pass | | 26.6.2 (25G83), 2026-12-01: `a1dbd62` activated the app without showing its remote window. On `349d717` a single card click restored minimized Pine, unhid and raised Slate, switched to Slate on Desktop 2, and switched to full-screen Slate. With the override on, both local cases still worked and both remote cases activated local Pine without changing Space. The fixture stayed protected. Removed the override and returned both windows to Desktop 1. |
| M17 | Middle-click closes; hover buttons; the card menu; Minimize All; Close All | B | V | Pending | Pending | `DockPanelHitTests` | |
| M18 | Text-only mode without Screen Recording; no prompt on hover | B | V | Pending | Pending | | |
| M19 | An app with 40 windows: cards shrink a size, then the panel scrolls; no card is out of reach. A 100-window app shows the windows read so far, then “More windows…” as the last cell, which scrolls into reach and VoiceOver reaches. Apps with no open windows show their card | | V | Pending | Pending | `DockPreviewRulesTests` | |
| M20 | Stage Manager on: previews are readable or text-only, never stuck | B | | Pending | N/A | `WindowCatalogRulesTests` | |
| M21 | 10 min idle with the module on: the display sleeps | B | V | Pending | Pending | | |
| M22 | VoiceOver on: paused by default. With the switch on, the announcement plays and cards are readable; with the pointer parked over a document, VoiceOver moves into the panel and the panel stays | B | | Pending | N/A | `DockPauseRulesTests` | |
| M23 | Engaged ⌘W, ⌘M, ⌘H, ⌘Q and Esc act on what's under the pointer. Over the header or a gap, ⌘W and ⌘Q do nothing and reach no app. No handled key reaches the frontmost app; bare letters, arrows and Return do. Hold ⌘Q over the last card for 2 s: only the previewed app quits | B | V | Pending | Pending | `DockKeyRulesTests` | |
| M24 | The keys tap is disabled while not engaged and gone with the module off (`CGGetEventTapList`) | B | | Pending | Pass | | Additional coverage on Tahoe 26.6.2 (25G83), Dec 1–2, 2026: on `a1dbd62` the tap vanished after three panel exits. On `349d717`, Escape still worked after six cycles. Enumeration for PID 5410 showed the tap disabled with the pointer away and absent with Dock Previews off. After restoring the module, moving inside Finder’s card enabled the tap; leaving disabled it again. |
| M25 | Dock click actions: Hide, Minimize and restore-all; a normal Dock click is never lost | B | V | Pending | Pending | `DockClickRulesTests` | |
| M26 | Revoke Accessibility with each tap enabled: no freeze over 30 s; the feature stops with its row | B | | Pending | N/A | `DockPageRulesTests` | Then grant it again without relaunching: click actions work at once, and keys at the next preview |
| M27 | Settings page, Advanced, both Restore Defaults, Permissions rows | B | V | Pending | Pending | `DockControlsTests`, `DockPageRulesTests` | |
| M28 | DockDoor running: paused with the row text; Run Both Anyway works | B | | Pending | N/A | `KnownDockToolsTests`, `DockPauseRulesTests` | |
| M29 | Fresh install onboarding with Dock Previews on; five module rows fit at the default text size | B | V | Pending | Pass | | Tahoe 26.6.2 (25G83), 2026-12-02, installed `9d7dfdf`: launched with Snaptic’s preferences absent in the existing guest account. All five distinct rows fit without scrolling. Turning on Dock Previews changed only its switch. With only Dock Previews selected, setup reached Done and saved the selection and completed state. The previous guest preferences were restored and compared equal. |
| M30 | Upgrade from 0.4.0: the New card; Turn On. A protected app added in 0.5 survives a downgrade to 0.4.0, and Restore Defaults on either page; the downgrade keeps every other setting | B | V | Pending | Pass | `ConfigDockTests`, `ConfigMigrationsTests` | 2026-12-01, 26.6.2 (25G83), `a1dbd62`: Dock Previews was off; General showed “New: Dock Previews”; “Turn On” enabled it. Preview Samples stayed in the protected list after each module's Restore Defaults and appeared in 0.4.0's switcher settings. All seven compared settings stores matched their pre-downgrade values in 0.4.0 and again on return to 0.5.0. |
| M31 | `snaptic dock status`, `status --json`, `pause`, `resume`, and every exit-2 and exit-5 text. In Safe Mode, `status` answers `state=paused reason=safeMode` and `pause` exits 5 | B | V | Pending | Pending | `DockCommandGrammarTests`, `--selftest-controls` | |
| M32 | AX observers (`FocusTracker.liveObservers` plus the Dock observer). Dock Previews alone: 1 at rest, 2 while a preview is up, 1 again within 3 s of the hide. With the switcher on too: the switcher's count + 1, unchanged by a preview. Module off: the switcher's count | B | V | Pending | Pending | | |
| M33 | Safe Mode: the page row and the menu read “Paused in Safe Mode”; `dock status` gives `state=paused reason=safeMode`; the switcher shows minimized windows with the last-seen thumbnail or the icon; diagnostics show `hwCapture: safeMode`, 0 private captures (the probe included) and 0 Dock counters | B | V | Pending | Pending | `DockPauseRulesTests` | A click raises through activation and `kAXRaiseAction` only (R) |
| M34 | Backup export and import include Dock Previews settings and the protected apps; importing a backup with fewer protected apps keeps the current ones | B | V | Pending | Pending | `KitBackupTests` | |
| M35 | Crash-guard drill, once per symbol: `SNAPTIC_DEBUG_TRAP_IN=<symbol>` traps; the next launch disables only that symbol and shows its feature's row; Try Again clears it, and the next hover captures. The give-back drill, `SNAPTIC_DEBUG_TRAP_IN=symbolicHotKeys.giveBack`: the §4.17 row shows on the Window Switcher page with the switcher off, the list survives a relaunch, and Try Again gives ⌘⇥ back | B | | Pending | N/A | `CrashGuardTests` | Both the switcher and the Dock page halves |
| M36 | Right-click and long-press a Dock icon with the panel up: the Dock menu is never covered | B | V | Pending | Pass | | Tahoe 26.6.2 (25G83), 2026-12-02, `9d7dfdf`: with Finder’s thumbnail visible, a right-click and a separate 2.704 s primary hold at the same point each showed Finder’s unobstructed Dock menu. After Escape (right-click) or release (hold), the preview stayed hidden with the pointer parked and returned on re-entry. On 27.2.1 (26B131), `1b93a42`, only the right-click has been observed. |
| M37 | Hide the App on: 50 clicks on background apps' icons hide nothing | B | V | Pending | Pending | `DockClickRulesTests` | |
| M38 | Share the screen (QuickTime and a browser meeting). Point at an app with a minimized window. Record whether its thumbnail appears in the share | B | | Pending | N/A | | If it does, Known limitations and the Window thumbnails help say so in those words |
| M39 | Revoke Screen Recording with both modules on: purge, then text-only, with no prompt | B | V | Pending | Pending | | |
| M40 | Park the pointer on the panel for 3 s, then type a sentence and press ⌘W: every key, ⌘W included, reaches the frontmost app. Move into the panel, wait 4 s, press ⌘W: it reaches the frontmost app | B | V | Pending | Pending | `DockKeyRulesTests` | |
| M41 | Quit from the header with unsaved work: the app asks to save; Finder has no Quit | B | | Pending | N/A | | |
| M42 | With VoiceOver off, ⌃F3 and Full Keyboard Access through the Dock: no previews | B | V | Pending | Pending | | |
| M43 | `snaptic dock pause 5m`: page row, menu and Resume agree; a relaunch resumes. Pause, then revoke Accessibility: row 4 and “Paused until…” [Resume] show, and `dock resume` answers “Dock Previews’ pause is cleared.” | B | V | Pending | Pending | `DockPauseRulesTests`, `DockCommandGrammarTests` | |
| M44 | Onboarding with Dock Previews as the only module: menu presence `.inSnapticMenu`; the Snaptic icon shows and the last step's text is true. With Accessibility revoked, the row-4 status item shows and there's no mark | B | V | Pending | Pass | `KitModulesTests` | Tahoe 26.6.2 (25G83), 2026-12-02, `9d7dfdf`: the last step directed the user to Snaptic’s menu bar icon. The icon opened the single-module menu; Dock Previews had saved `inSnapticMenu`. With Accessibility granted, the menu offered Pause. Revoking it in guest System Settings changed the menu to Needs Permission and Open Accessibility Settings, with no tab or attention mark. The grant and original profile were restored. |
| M45 | Switcher Window thumbnails off: the switcher never shows a thumbnail, even one the Dock captured | B | V | Pending | Pending | `ThumbnailIndexTests` | |
| M46 | Increase Contrast, Reduce Transparency and Reduce Motion each look as §4.7 says | B | V | Pending | Pending | | |
| M47 | Dock-not-readable row through the DEBUG test hook; Try Again; `dock status` gives `state=unavailable reason=dockUnreadable` | B | | Pending | N/A | `DockPageRulesTests` | DEBUG build with `SNAPTIC_DEBUG_DOCK_UNREADABLE=1` |
| M48 | Private windows and protected apps: no title, thumbnail or cache entry in either module | B | V | Pending | Pending | `WindowCatalogRulesTests` | |
| M49 | Idle 10 min with the module on: Snaptic's idle wake-ups (`top -stats pid,idlew`) are within 1 per second of the module being off | B | | Pending | N/A | | |
| M50 | Module on and off 20×: every live counter returns to 0; EventLog `dock.started` and `dock.stopped` counts match the cycles | B | V | Pending | Pending | `DockLiveTests` | |

## What a result changes

- **S0-2:** the Dock gives each copy its own tile (2026-11-17), so the “· 2 instances” header isn't built. Which
  copy a tile shows is PC-5.
- **S0-9:** `Permission.inputMonitoring` joins the Permissions rows if the mouse tap needs it.
- **S0-15:** `KnownDockTools` gains each tool's team id.
- **S0-32:** the guide's Switching from DockDoor table is corrected wherever DockDoor's real default differs.
- **M38, S0-5, S0-6, S0-9:** each adds its Known limitations sentence if the result calls for it (PLAN §R4,
  D1).
- **PC-3, PC-5, PC-6:** the owner's answer, recorded in PLAN §R4, plus the code change when PC-5 takes the
  launch-date mapping or PC-6 takes (a) or (b).
- **PC-4:** if the `.transient` probe window shows a tile in Mission Control or App Exposé on 26, the AX and Spaces
  probes become presence-only (PLAN §5's S0-5 answer) and the window goes.
- **Any Fail:** a PLAN §R4 row, and the fix before release when the row is a Blocker.
