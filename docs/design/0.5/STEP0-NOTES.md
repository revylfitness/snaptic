# 0.5 Dock Previews — S0 results

**0.5 platform decision (2026-12-01):** Apple silicon and macOS 26.0 or later. Intel Macs stay on 0.4.0. Results from earlier universal builds below are dated measurements.
References to 14/15 in the dated measurements describe the previous plan. Those app runs are retired.
[Carried forward](#carried-forward-owner-or-hardware) and the [release checklist](MANUAL-CHECKS.md#release-sessions) track the
replacement macOS 26 runs on Apple silicon. No earlier result has been credited to 26. The [December headed session](#headed-dock-checks-on-88965d0) found two pointer failures; the [fix and retest](#dock-reveal-and-far-card-retest) follow below.

Host: macOS 27.2 (26B123), Apple Silicon (M4 Pro). Displays: an external 2560 × 1440 main display at 1 px per pt,
frame (0, 0), visible frame (0, 88, 2560 × 1322), plus the built-in 1728 × 1117 pt display at 2 px per pt to its
left, frame (−1728, 323). No 5K display. Dock: bottom, no auto-hide, no magnification, tile size 62. Spaces: one
desktop Space per display ("Displays have separate Spaces" is on), no full-screen Spaces, Stage Manager off.
Snaptic was running and wasn't touched. No other Dock preview tool was installed. The harness ran under the host
terminal app's grants: Accessibility trusted, Screen Recording preflight true.

The harness was a set of throwaway Objective-C tools in `/tmp/s0-dock/` (not committed), built with `clang`. They
read the Dock's AX tree, `CGWindowListCopyWindowInfo` and SCK, resolve the §4.12 symbols with `dlsym` and `dladdr`,
and draw the two-colour 4 × 4 pattern in windows of their own. S0-23 and S0-26 use child processes of the harness
as the target app. On 2026-11-13 the harness never moved the pointer, posted events, installed a tap, wrote defaults,
called a setter, or touched another app's windows. Other apps' windows were captured only to record success, size, scale
and whether a 16 × 16 greyscale downsample is blank. No image was kept and no title was printed, and the results
below give app and window classes, not names. The owner-session blocks (from 2026-11-14) went further, as each row
says: they moved the pointer, posted clicks and keys, installed taps, and acted on other apps' windows (Block 1's
S0-10 and S0-26). In Block 2 every posted click and key went to the harness's own panels, its own test apps or
their Dock tiles, with a test app front, except S0-20(b)'s ⌥⇥, arrows and Escape, which went to the product's
switcher. Pointer moves started and ended there; S0-21's paths crossed neighbouring tiles on the way to the panel.
Each run started after 45 s with no input, stopped posting at any input it didn't post, and put back the pointer
and the frontmost app after.

Run on 2026-11-13, with the owner using the Mac, so only rows that don't disturb them ran. **No macOS 15 VM is
available, so the 15 leg of every row is an owner check before R (§5).** "Carried" means the row or leg needs the
owner's hands, their permission for a scripted change, or hardware. Each one is listed under **Carried forward**,
with the item it gates, and grouped under **Owner session**.

| # | Result | Verdict |
|---|---|---|
| S0-1 | Dock pid's AX app has one child, an `AXList` (`AXHorizontalOrientation`), frame (219, 1348, 2122 × 82) in AX coordinates. 35 items: 28 `AXApplicationDockItem`, 2 `AXSeparatorDockItem`, 4 `AXSpacerDockItem`, 1 `AXTrashDockItem`. While our window was minimized, an `AXMinimizedWindowDockItem` appeared 556 ms after `miniaturize:` (no `AXURL`; actions `AXPress`, `AXShowMenu`). All 28 app items carry a file `AXURL`. The 19 with `AXIsApplicationRunning` = 1 all resolve by URL, one to one, to the 19 running regular apps. Two tiles with `AXIsApplicationRunning` = 0 have a URL that matches a running app's bundle, so the match must require `AXIsApplicationRunning` = 1. Item frames are 66 × 82 at y 1353, so they reach 5 pt below the list's bottom edge: containment uses the union of item frames, not the list frame. `AXSelectedChildren` is readable and empty at rest. No folder or URL tiles were in the Dock. | **Pass** on 27.2. The folder/link leg passed in Block 3 on 27.2.1; 15 remains |
| S0-2 | **2026-11-17, Block 1, Dock bottom.** The harness moved the pointer across the 27 app tiles, 250 ms each, and logged `kAXSelectedChildrenChangedNotification`: **27 of 27 selected, move to note p50 2.4 ms, p95 6.1 ms, max 9.8 ms**; the selection emptied 319 ms after the pointer left the Dock. Every running tile's URL matched its app's bundle path except one: a tile that reports `AXIsApplicationRunning` = 1 although that app has no process (seen again later; the product's match gives no pid for it, as for a tile that isn't running). Reads during the run, off main: `AXSelectedChildren` p50 0.44 ms, p95 0.71 ms (513 reads); snapshot p50 3.4 ms, p95 5.2 ms; 0 errors. **Two copies** (a harness test app opened twice with `open -n`): the Dock shows **one tile per copy**, side by side, and pressing the first raises the earlier copy. After the first copy quit and a third started, the remaining copy's tile came first and the new one second, so tile order is launch order. Each tile fires its own note (13.7 and 3.7 ms). Both tiles carry the same `AXURL`, so each resolves to both pids. | **Pass** for bottom (p95 6.1 ms against 50 ms). Two copies **recorded**: separate tiles, so no “· 2 instances” header; which copy a tile shows is PC-5. Left, right, magnification, auto-hide (Block 3), translocation and 15 legs carried |
| S0-3 | On 27.2.1, all ten Dock restarts reattached within 2 s ([Block 3](#block-3-on-macos-2721)). | Restart **Pass**; sleep, lock, fast user switching and display changes carried |
| S0-4 | Our patterned window: signature **0.00 %** on screen at 1x (128 × 128) and 2x (256 × 256), app hidden, ordered out without animation, and never ordered in; **0.30 %** minimized (titled, 256 × 256). **Off screen (frame outside every display): NULL** for every option, including after being on screen. `sharingType = .none`: NULL everywhere. Times (0x900, 100 calls): p50 0.45–0.55 ms, p95 6.5–7.6 ms on 128–256 pt windows; p50 4.7–5.3 ms, p95 8.6–9.4 ms at 7.7 MP (the built-in display's full frame at 2x, 3456 × 2234). Memory at 7.7 MP: bare captures, peak 0.0 MB above baseline over 100 calls, +0.14 MB over 1,000. Capture plus a 480 px thumbnail draw: peak +3.4 MB over 100 calls, then +2.5 MB over the next 1,000 and, in a second run, +2.8 MB over 2,000 (flattening), 0 leaks. Whole-process peak: 108.9 MB in the bare run (which holds its own 7.7 MP and larger test windows) and 31.4 MB in the thumbnail run, both under the 150 MB bound; the 5K leg is carried. Ownership: Create rule, details below. | **Pass with plan change PC-1** (the off-screen result is NULL). Other-Space, full-screen, 5K, no-Screen-Recording and 15 legs carried |
| S0-5 | Every §4.12 symbol is exported from its planned image (table below). Every probe passes 1,000 of 1,000 with the same result, on the plan's probe window, except the capture probe, which needs PC-1. **(a) 2026-11-14, 27.2:** the plan's probe window (`.managed`, `.ignoresCycle`, `.none`, off screen) **shows in Mission Control**, a black 19 × 19 square at the main display's top right, for as long as it's ordered in, including when it's ordered in with Mission Control already open. App Exposé shows it as a tile when our own app is frontmost, and not with another app frontmost. The capture-probe window (PC-1) never appears. A real probe holds the window 1.3–29 ms (10 timed cycles over two runs), once per OS build. Of three variants, each with `.ignoresCycle`, all keep both probes' results (Spaces count 1; `_AXUIElementGetWindow` returns the number); in Mission Control `.managed` is laid out, `.transient` is taken off screen and `.stationary` stays where it is. **Retest 2026-11-17**, the harness frontmost (confirmed by `NSWorkspace`) with a titled control window: App Exposé showed the control window and one black tile, the `.managed` window's; `.transient` was off screen and `.stationary` didn't move. Seen through `CGWindowList` bounds and in screenshots of `.readOnly` copies. | **Pass** on 27.2 (capture probe with PC-1). **(a) Fail for the plan's window, fixed by PC-4** (`.transient`, which passes Mission Control and App Exposé). Logout and 15 legs carried |
| S0-6 | **2026-11-18, Block 2, Dock bottom.** A harness panel (888 × 231, non-activating, its bottom 6 pt above the tiles' top, as §4.7 places it) over an app tile at levels 3, 8, 19, 20, 21, 24, 25, 101 and 1000, with the pointer on the tile so the Dock's name label showed. The Dock's window is layer 20 and covers the whole display. The label is 68 × 33 and spans 2–35 pt above the tile's top, so a panel 6 pt off the Dock overlaps it. **At levels 3–19 the panel is below the Dock and the label shows over it. At 20 and above, the panel is above the Dock and covers the label.** At every level the panel's card took a click (one mouse-down, panel not key, our app not active), and the frontmost app didn't change at show, hover or click. The Dock's menu is a layer-101 window (S0-25), so `.statusBar` (25) is above the label and below the menu. | **Pass** for the Dock at `.statusBar` (25), as built. Full-screen Dock and two Spaces carried (Block 4) |
| S0-7 | On 27.2.1, both auto-hide modifiers put the resting Dock below the screen with no selection ([Block 3](#block-3-on-macos-2721)). | Rest frames recorded; hover and the settled panel anchor carried |
| S0-8 | Needs 10 min idle and 50 raises, which call raise symbols. | Carried |
| S0-9 | **2026-11-18, Block 2.** A listen-only session tap at the tail (listen 1, post 1, trusted 1) and the product's rules mirrored in the harness, with the hide done on the harness's own test apps. Each trial, picked at random, clicked a tile of one of two harness test apps: the front app's (which should hide it), the other app's, or the other app's twice 80–200 ms apart (which must not hide the app the first click activated). **Plain, 100 trials:** 126 tap downs, 48 hides, **0 wrong-app**. **Under a 50 ms load every 100 ms on main, 100 trials:** 132 tap downs, 47 hides, 0 wrong-app. **Secure Event Input on** (`IsSecureEventInputEnabled` 1), 10 trials: 13 tap downs (the tap still sees clicks), 5 hides, 0 wrong-app. **Flicker:** every hidden app's window was gone 11–30 ms after the hide started (p50 19, p95 26 ms) and never came back. One plain trial didn't hide: an app outside the run became active 8 ms after the mouse-up, so the confirm was ambiguous and the hide was skipped, as the rule says. Replaying the 210 trials through the real `DockClickRules` gave the mirror's decisions on every leg (not active 77, 85 and 8; ambiguous at confirm 1). **Activation order (for K3):** the Dock activates a clicked app that isn't front on the **mouse-up**: up to activation p50 3, p95 9, max 231 ms plain; p50 2, p95 52 ms under load; p50 12 ms with Secure Event Input. Down to activation p50 93–132 ms. The hide landed 107–178 ms after the up. | **Pass** for wrong-app hides and flicker; activation order recorded. TCC service undetermined (the host has both Accessibility and Input Monitoring) and Safari, Terminal and Finder reopen carried |
| S0-10 | Present now: 19 regular apps in seven classes (Apple other 5, Native other 5, Electron 4, Chromium-based 2, Catalyst 1, Finder 1, Terminal 1). Their 18 on-screen standard windows: AX 18, SCK 18, `CGSHWCaptureWindowList` 18 of 18 non-blank at scales 1 and 2 (p50 14.2 ms, p95 25.7 ms), SCK still non-blank (196 ms). Every AX window matched a `CGWindowList` frame, with no AX errors. Also 24 layer-0 windows that are **not on screen, not in AX, and not minimized or hidden**, from six of the apps, with no other Space in existence: all 24 in SCK (`onScreen` 0), 20 untitled, private capture OK for 24 but blank for 21 (one has alpha 0). What they are wasn't examined, since titles aren't read; background tabs and helper windows fit. **2026-11-17, Block 1:** 14 regular apps in six classes (Apple other 4, Native other 4, Chromium-based 2, Electron 2, Catalyst 1, Finder 1), 16 windows on screen, 17 CG-only windows not on screen (16 capture blank), 1 window already minimized. **Minimized**, one window per class (6, plus the one already minimized): AX 7 of 7, SCK 7 (`onScreen` 0), private capture 7 of 7 with content at scales 1 and 2 (p50 16.3 ms), SCK stills with content; 6 of 6 restored. **Hidden**, one app per class (6 apps, 15 windows): AX lists 8, as many as before (hiding drops no AX window); SCK 15 (`onScreen` 0); private capture 15 of 15, 5 blank; 6 of 6 unhidden. **Tabs** (Finder and Terminal; Ghostty isn't installed), in windows we opened: a background tab is its own layer-0 window, not on screen, **not in AX**, in SCK (`onScreen` 0), and private capture gives its content at 1x. The front window holds an `AXTabGroup`. **Odd apps**, each launched by the harness and quit after: Calculator (230 × 408), Photos (1200 × 720, **untitled**), an iOS app (1024 × 796) and a Java app (800 × 650) each have their window in AX, SCK and private capture (content), minimized too. The iOS and Java apps also have a 500 × 500 window that is not on screen and not in AX and captures blank. No PWA is installed. **Subroles:** AppKit windows (Finder, Catalyst, Calculator, Photos, the iOS app, Apple other, and one of the two Native other apps tried) report **`AXDialog` while minimized or while their app is hidden**; Chromium, Electron and Java keep `AXStandardWindow`. **Finder's desktop window:** none here (`CreateDesktop` is false; not changed). **Spaces read** (read only, `SLSCopySpacesForWindows` mask 7, per window): of the 14 CG-only, not-on-screen windows of at least 100 pt (11 apps), **13 report no Space** and are dropped as planned. **One reports the active Space**: an Apple app's untitled 475 × 600 window, alpha 1, capture blank, whose app's one AX window is on screen. The catalog would list it as “Window on another Space”. The minimized window reports its display's Space; on-screen windows report the active Space (13) or the built-in display's (2). | **Recorded** for minimized, hidden, tabs and odd apps. **Fixed:** the Dock path dropped a minimized untitled AppKit window (Photos) as an untitled dialog (§R4, `effectiveKind`). **Open:** an ordered-out window on a current Space passes the Spaces filter (PC-6). Other-Space and full-screen (Block 4), recapture after wake (Block 6) and Sidecar carried |
| S0-11 | Needs Stage Manager. | Carried |
| S0-12 | The bottom Dock on the main display converts correctly: AX (219, 1348, 2122 × 82) to Cocoa y = 1440 − 1348 − 82 = 10, inside the main screen; item frames to y 5. **2026-11-17, Block 1, Dock on the 2x display:** with the pointer pushed at the built-in display's bottom edge, the Dock moved there. AX (−1691, 1040, 1654 × 67) converts with the main display's height (as `DockGeometry.cocoaRect(fromAX:primaryHeight:)` does) to Cocoa (−1691, 333, 1654 × 67): inside the built-in screen (frame (−1728, 323, 1728 × 1117), scale 2), 10 pt above its bottom edge. Hover there: 8 of 8 selected, p50 5.0 ms, p95 8.6 ms, max 18.1 ms, 0 errors. Moved back, the Dock converts to (219, 10) again. | **Pass** for the main display and for the 2x secondary display (mixed scales). Display-above leg carried (Block 4) |
| S0-13 | Needs Mission Control, App Exposé, Launchpad, Spotlight and Stage Manager while hovering. | Carried |
| S0-14 | At rest, off main, 500 reads: `AXSelectedChildren` p50 0.013 ms, p95 0.018–0.035 ms, max 0.131 ms. One item's six attributes in one call: p50 0.022 ms, p95 0.028–0.034 ms, max 0.15 ms. Full snapshot (children plus six attributes per item): p50 0.8 ms, p95 0.92–1.10 ms, max 1.39 ms. Cold attach: 16.9–36.4 ms. Main-thread heartbeat worst lateness about 1 ms. **Stalled app** (our child blocking its main thread 5 s): off-main reads return `kAXErrorCannotComplete` at the set timeout (0.15 s → 155 ms, 0.5 s → 502 ms, 1 s → 1001 ms; the global default returned at 1.5 s), and read normally (2.3 ms) after. Our main thread's worst lateness over the run: 3.4 ms. **2026-11-17, Block 1:** hover-20, the harness across 20 tiles in 2 s: **20 of 20 selected, move to note p50 3.5 ms, p95 7.4 ms, max 16.9 ms**; `AXSelectedChildren` p95 0.75 ms; 0 errors. By phase (hover read p95; snapshot p95; our main thread's worst lateness): base 0.65, 5.1, 7.9 ms; Mission Control 0.72, 4.9, 9.7 ms; App Exposé (no hover) —, 4.9, 6.6 ms; a launch bounce 0.79 (one read took 56 ms), 5.2, 21.8 ms; after 0.81, 6.1, 24.4 ms. 0 errors in every phase. Control, the same phases with the reader off (worst lateness, reader on and off): base 14.8 and 18.3 ms, bounce 7.7 and 9.2 ms, after 23.1 and 23.3 ms. The main thread is as late without the reader, so the reads, which run off main, don't cause it. | **Pass** at rest, for the stall, hover-20, Mission Control, App Exposé and the bounce: no read runs on main, and main's lateness is the same with the reader off. Magnification leg carried (Block 3) |
| S0-15 | See the table below. | **Recorded**. Team ids carried |
| S0-16 | Needs VoiceOver. | Carried |
| S0-17 | Every probe 1,000× in batches, off main, on our own windows. Before, between and after each batch: other apps' on-screen window order, the frontmost app, the probe window's Spaces, all 256 symbolic hotkey states (SLS and CGS), and SHA-256 of `com.apple.spaces.plist` and `com.apple.symbolichotkeys.plist`. **No change in any of them**, in any batch or over the run. Results identical in every call. | **Pass** on 27.2. 15 leg carried |
| S0-18 | Needs Screen Recording off. | Carried |
| S0-19 | 2026-11-14, 27.2. Other apps' windows, 50 rounds per path paced 2 s apart, with system windows (0.5 s) and the menu bar's AX extras (8 s) logged throughout. **Private path** (4 on-screen windows and 1 minimized, 250 captures): all ok, p50 35 ms on screen and 31 ms minimized; the screen-recording indicator (Window Server `StatusIndicator`, one per display) was up from the watcher's first sample (33 s in) to the end, with Control Center's “Audio and Video Controls” extra (absent just before the phase), and both went about 12 s after the last capture; tccd +1.8 s CPU. **ScreenCaptureKit** (4 on-screen windows, 200 stills, 25 list reads): all ok, p50 79 ms, list read p50 55 ms; the indicator was made and removed with each round (about every 4 s), with no menu extra; tccd +4.1 s CPU. **Neither path showed a reminder, an alert or a notification.** Seen through the window list and the AX tree, not by eye. | **Pass** (no per-call alert). Neither path is quieter by the plan's test (both show the indicator), so the order stays; Known limitations gained the sentence |
| S0-20 | **2026-11-18, Block 2**, with a harness test app front. **(a)** A non-activating harness panel that can become key, shown with `makeKeyAndOrderFront`: it became key and took 3 of 3 typed keys and Escape. After it hid, focus went back to the same window of the test app. But **becoming key activated the harness** (accessory policy, as Snaptic is): it was the frontmost app and the AX focused app while the panel was up. **(b)** A head tap that consumes arrows (like `DockKeys`) and a listen-only tail tap, with the owner's Snaptic running. Control: an arrow reached the tail. **With our head tap passing keys through**, ⌥⇥ opened the product's switcher (two windows, layers 101 and 100) and both arrows reached it (0 swallowed); Escape closed it. **With our head tap engaged**, it swallowed 2 of 2 arrows and they never reached the switcher. | **(a) Recorded:** the panel doesn't get keys without activating the app, so the keys tap stays (the “S0-20(a) passes” contingency doesn't fire). **(b) Pass** while the Dock keys tap stands aside, which `DockKeys` already does (never enabled while the switcher's session is active). (c) carried (Block 5) |
| S0-21 | **2026-11-18, Block 2, magnification off.** 20 moves from a harness test app's tile (item 32) to the far card of a harness panel set up as the product's (1180 × 231 over that tile), each 250–800 ms long with a random sideways bulge of up to ±40 pt, alternating the first and last cards, 1,302 pointer samples logged with the Dock's selection notes. Replayed through the real `DockPreviewPolicy` (delay 0.2 s) with the live Dock geometry and with the plain one: **19 of 20 in both**. The failure, trial 5 (250 ms to the last card, bulge +40), swapped to the next tile (item 33) at +85 ms: its first 90 ms ran nearly flat (≤ 3.4°) at mid-tile height, under the 6.5° ray to the panel's near corner, so the rule can't tell it from a slide along the Dock. No setting of the 50 ms and 120 ms numbers fixes it without breaking a slide. A swap dwell (the next item must stay selected for a while before it swaps) of 40 ms fixes an earlier run and 60 ms fixes this one. Run 1 (18 of 20) is set aside: the harness's path put the bulge in the wrong place, fixed for run 2. | **Fail (19 of 20)**: owner's choice, PC-7. Magnification on carried (Block 3) |
| S0-22 | **2026-11-18, Block 2.** The pointer rested on a harness test app's tile (item 33, not kept in the Dock) while the harness quit that app. Before: items 31–33 were 66 × 82 app tiles, item 34 a 30-pt separator. The quit tile shrank in place, from 66 × 82 to 1 × 17 over about 540 ms (sampled every 60 ms). At +599 ms the separator was under the pointer, and at +658 ms the list had 36 items. The tiles after it moved left by half a tile (33 pt), since the Dock re-centres. With the pointer still, the Dock posted **no selection notification** during or after the reflow; the last one was the quit item, before the quit. | **Pass:** the product clears the selection on `appTerminated` and applies the 8-pt lockout, and no new selection arrives while the pointer is still |
| S0-23 | Running apps have 0–2 AX windows each: per-pid read p95 0.2–6.5 ms, max 35 ms. Synthetic, our child process with N titled windows parked off screen, 20 reads off main (app element, `AXWindows`, seven attributes per window): **1: p95 0.29 ms; 10: p50 0.39, p95 2.6 ms; 50: p50 2.8, p95 7.5 ms; 100: p50 5.1, p95 8.6, max 32.6 ms.** Cold first read 9–59 ms. Every window seen and titled. The `CGWindowList` per-pid filter (copy all, filter by pid): p95 7.7–9.2 ms at every N. | **Pass** for 10 windows (p95 2.6 ms against 150 ms) and recorded for A3. Without-Screen-Recording and untitled other-Space legs carried, and a real 50–100-window app |
| S0-24 | **2026-11-18, Block 2.** Two magenta-and-cyan harness panels side by side over a test app's tile: one `sharingType = .none` (as the product's) and a `.readOnly` control. Each panel's rect was captured three ways. **`.none` panel:** magenta and cyan fraction 0.000 in `SCScreenshotManager`, an `SCStream` frame and `screencapture`. **`.readOnly` control:** cyan 0.949, 0.949 and 1.000. So on 27.2 SCK and `screencapture` leave the panel out, as planned. Not run: QuickTime or a browser meeting, which use SCK. | **Recorded:** not in SCK captures on 27.2, so Known limitations need no sentence for 27.2. 15 leg carried, and optionally QuickTime or a meeting |
| S0-25 | **2026-11-18, Block 2**, on a harness test app's tile with the product's panel up (the owner's installed 0.5.0 build: delay 0.2 s, windowless apps on). **Menu notifications:** adding `kAXMenuOpenedNotification` or `kAXMenuClosedNotification` on the Dock's app element or its list returns `kAXErrorNotificationUnsupported` (−25207), so they never arrive. **Right mouse-down held 300 ms:** the panel was gone by +177 ms (that includes the 0.15 s fade). The Dock's menu (an `AXMenu` child of the tile; a layer-101 window, 200 × 143) was up by +342 ms. A posted right-click held 80 ms opened no menu. **Press on the item:** the panel was gone by +177 ms. The menu appeared at about +560 ms and closed within 0.3 s of the release; the front app didn't change. In both cases the Dock notified no selection as its menu opened, then the item again when it closed with the pointer still on the tile. **The panel came back about 0.28 s after the menu closed**, because the empty selection had ended the latch. **Click on the frontmost app's tile:** the panel was gone by +181 ms and stayed hidden through 1.5 s of moves on the tile; the frontmost app didn't change. **Drag:** a file was dragged from a harness panel over two app tiles (moving 0.7 s and 0.9 s, then held still 1.5 s) and back to its source, where the drop was rejected. The Dock reported no selection throughout, no panel showed, and the frontmost app didn't change. **Also found:** the Dock notifies as the pointer leaves an item while it's still selected, then clears the selection about 50 ms later without a notification. Coming back notifies with the same item, which the observer dropped as a duplicate, so the panel didn't show again for that item. | **Fail, fixed** (§R4): the observer delivers the same item again (5d6846e), and a selection of no item keeps the latch (15713f3). The menu is never covered: the panel hides before the menu shows, and level 25 is below the menu's 101. The menu notifications never arrive, which is the known limitation. Recheck with a rebuilt app. 15 leg carried |
| S0-26 | Our child's windows, one `AXObserver` on its own thread. Registration: `AXObserverCreate` under 0.1 ms; the first app-element add 8–34 ms, the other three under 0.4 ms; `kAXUIElementDestroyedNotification` per window, 100 windows 3.2 ms in total (max 1.2 ms for one). Delivery, 10 each: **created p95 5.8–6.8 ms, title changed p95 1.0–1.6 ms, destroyed p95 3.8–12.5 ms. Miniaturized 550–554 ms and deminiaturized 535–536 ms (3 each)**, which is when the Dock's minimize animation ends and the window's state changes. **2026-11-17, Block 1, other apps:** one observer per app on Finder, Safari, a Chromium-based browser (Chrome isn't installed), an Electron app and Terminal. In each, the harness opened a window, changed its title, minimized it, restored it and closed it, 5 rounds. App-element registration 22–43 ms. Delivery, ms from the action, over all five apps: **created 16–123, title changed 1.2–142, destroyed 3.0–65; miniaturized 546–631, deminiaturized 546–573**, in every round. | **Fail for minimize and restore, answer taken.** Created, title changed and destroyed pass for every app. Miniaturized and deminiaturized miss 0.5 s by 46–131 ms in every app, as with our own windows, so the 1 s tick in the build stays unless the owner takes PC-3 |
| S0-27 | **2026-11-18, Block 2.** A non-activating harness panel at `.statusBar` over a test app's tile. Each trial clicked a card, which raised a window of the other of two harness test apps (separate processes, so for the harness they're other apps), alternating 10 times per way. **Activate + `AXMain` + `AXRaise`: 10 of 10. `yieldActivation` then `activateFrom` + `AXMain` + `AXRaise`: 10 of 10. `AXFrontmost` + `AXMain` + `AXRaise`: 10 of 10.** A raise counts when the target app is front, its window is the top layer-0 window and it's the app's AX main window. Every card click arrived on the first click with the panel not key and the harness not active. | **Pass** (30 of 30). Other-Space leg carried (Block 4) |
| S0-28 | Needs a 1 kHz mouse. | Carried |
| S0-29 | Needs taps and an Accessibility revoke. | Carried |
| S0-30 | **2026-11-18, Block 2.** A harness panel over a test app's tile with a test app front, three posted clicks per variant. **The product's settings (can't become key, accepts first mouse): 9 of 9 in the re-run**, including the run's first click; panel never key, harness never active, the front app unchanged. Not accepting first mouse: 3 of 3 too. Can become key: the first click made the panel key and **activated the harness**; with first mouse off as well, that first click reached the panel but not the card. In run 1, the very first click reached neither the panel nor the card (cause not found; the panel had just been shown), and the next 2 acted; it didn't recur in the re-run. | **Pass** on 27.2 with the product's settings, as built. 26.3+ carried (Block 7) |
| S0-31 | Optional 8 h soak. | Incomplete; see the [Tahoe sampling record](MANUAL-CHECKS.md#tahoe-stability-run) and the owner's December 2 release decision in that checklist. |
| S0-32 | DockDoor run as a black box. | Carried |

**No §5 scope contingency fires.** S0-1 passes on 27.2. Its 15 leg, and S0-2 on both OSes, are still open, and
either can still take Dock Previews out of 0.5.0.

## Plan changes named (PLAN.md not edited)

- **PC-1 (S0-4; §4.12 step 4, "The probe window" and the `CGSHWCaptureWindowList` bullet; §4.9 content check).**
  On 27.2 a capture is clipped to the part of the window's frame that lies on a display. A window wholly off screen
  gives NULL, so the shape-only probe on the off-screen, `sharingType = .none` probe window would get "no answer" on
  every attempt, and private capture would never turn on. Change: the capture probe uses a second 64 × 64 window
  that is **never ordered in**, framed inside the main screen's visible frame, with `sharingType = .readOnly` and
  the same pattern. It isn't shown, isn't in `CGWindowList` and has no Space, and S0-5a found it in neither Mission
  Control nor App Exposé. It captures with signature 0.00 % (64 × 64, 1,000 of 1,000; p50 0.32 ms, p95 4.2 ms, max
  16.8 ms). So on 27.2 the probe passes **with the pattern check**, and §4.9's shape-only branch isn't reached. The
  Spaces and AX probes keep the ordered-in, off-screen, `.none` window (made `.transient` by PC-4).
- **PC-2 (S0-4; §4.12 step 5 result classes; §4.9 shape).** Add "NULL for a window whose frame is on no display" to
  *no answer*, next to "a window that closed". A partly off-screen window gives an image of the visible part only
  (for example 32 × 64 for a 64 × 64 window half off screen). It passes the 4× shape rule; card layout must not
  assume the window's aspect ratio.
- **PC-3 (S0-26; proposed).** `kAXWindowMiniaturizedNotification` and `kAXWindowDeminiaturizedNotification` arrive
  when the minimize animation ends, about 0.54 s after the call with the Dock's current effect. Either the 0.5 s
  bound for these two counts from that moment (when the minimized state actually changes), or the row's answer (a 1
  s tick while the panel is up) applies to these two. The other-app leg (2026-11-17) gives 546–631 ms in all five
  apps, so the owner decides now; the build has the 1 s tick.
- **PC-4 (S0-5a; §4.12 step 4, "The probe window").** On 27.2 Mission Control lays out the probe window with its
  normal (`.managed`) collection behaviour, though its frame is on no display: a black 19 × 19 square at the main
  display's top right while it's ordered in. App Exposé shows it when our own app is frontmost. The exposure is short
  (a probe holds the window 1.5–29 ms, once per OS build), but it fails "never shows". Change: the probe window's
  collection behaviour is `[.transient, .ignoresCycle]`. A `.transient` window still has a Space
  (`SLSCopySpacesForWindows` count 1) and is in our `AXWindows` with `_AXUIElementGetWindow` returning its number, so
  both probes keep their checks; Mission Control and App Exposé (our app frontmost, retest 2026-11-17) take it off
  screen while open. Owner's choice, 2026-11-17, over §5's answer (the probes that need the window become
  presence-only), which is kept in reserve. Open: Mission Control and App Exposé on the 15 leg. If `.transient` shows
  a tile there, §5's answer is taken.
- **PC-5 (S0-2 two copies; §4.3, §4.8, Y-16; proposed).** On 27.2 the Dock gives each running copy of an app its own
  tile, in launch order, and every such tile has the same `AXURL`. `DockReaderRules.pid` gives a shared path or
  bundle id to the lowest pid, so every copy's tile would show the first copy's windows. Proposed: among running
  tiles with one URL, the n-th tile in Dock order maps to the n-th copy by `launchDate`. Or keep the lowest pid and
  add a Known limitations sentence. Either way the “· 2 instances” header isn't built, since the Dock never merges
  copies. Not tried: copies of an app that is also kept in the Dock. The owner decides.
- **PC-6 (S0-10 Spaces read; §4.8 other-Space rule, K4; proposed).** The Spaces filter drops 13 of the 14
  ordered-out, CG-only windows. The 14th, untitled with alpha 1, reports the active Space, so the catalog lists it
  as “Window on another Space” (the Dock path keeps untitled windows), with a blank capture. A window on a Space
  that a display is showing, but not on screen, not minimized and not hidden, isn't on another Space. Proposed: drop
  a CG-only window whose Spaces are all current Spaces. Ways to know the current Spaces: **(a)** the Spaces that
  on-screen windows report, from the call the filter already makes (no new symbol; windows on more than one Space
  are left out of the set; a display with no on-screen window adds nothing, so that display keeps today's
  behaviour). On this run that set is exactly the two current Spaces. **(b)** A new private read of each display's
  current Space, with its own §4.12 contract, image check, probe and kill switch. **(c)** No change, and a Known
  limitations sentence. The owner decides; the other-Space leg (Block 4) then checks that a real other-Space
  window stays listed.
- **PC-7 (S0-21; §4.2 swap intent, K3; proposed).** With magnification off, 19 of 20 recorded moves keep the
  original app; the bar is 20 of 20. The failing move left the tile nearly flat at mid-tile height for its first
  90 ms, so its direction didn't point into the triangle and the next tile's selection swapped at once. By
  direction it can't be told from a slide along the Dock, so tuning 50 ms and 120 ms doesn't fix it without
  holding slides too. **(A)** Keep the rule and accept that a fast, flat start swaps to the next tile (the user
  can come back to the tile). **(B)** Add a swap dwell: a new selection while the panel is up swaps only after it
  has held for 60 ms (40 ms covers run 1, 60 ms run 2), and K3's table gains the rows. Sliding along the Dock then
  swaps 60 ms later, so M7's “swaps at once” becomes “within 60 ms”. Magnification on (Block 3) runs either way and
  may move the number. The owner decides.

**Owner decisions, 2026-11-30 (supersede the proposals above).** PC-7 **A**: keep immediate swaps and accept the observed flat-start miss. PC-3 **A**: measure minimize/restore delivery from the end of the animation; rely on the notification for the window read. PC-5 **A**: map the n-th running tile at a URL to the n-th copy by launch date. If the dates, tile count or selection cannot identify a copy, show no preview for that ambiguous match. PC-6 **(a)**: infer current Spaces only from on-screen normal windows reporting a single Space. Drop a CG-only, non-minimized, non-hidden window only if all its nonempty memberships are in that set. Block 4 still has to confirm a genuine other-Space window in the app. No new private symbol.

## Also recorded

- **The ownership of `CGSHWCaptureWindowList`'s result** follows the Create rule: the array's retain count is 1 and it
  holds the image, so the caller releases it once (Swift: `takeRetainedValue()`). Fifty unreleased 4 MB captures
  grew our footprint by only 0.2 MB, so the pixels aren't in our heap (presumably memory shared with the window server).
- **Capture options.** 0x100 gives backing pixels (2x on the built-in display); 0x200 and 0xA00 give 1x there. No
  option (0x000, 0x100, 0x200, 0x800, 0x900, 0xA00) captures a window that is wholly off screen. A window captured during its order-out animation came back 126 × 126 and blank, while
  `animationBehavior = .none` gave the full pattern. Alpha 0 captures blank. A window below the desktop level
  captures normally.
- **The other-Space rule needs its Spaces filter (K4).** The 24 windows under S0-10 are `!minimized && !hidden &&
  !onScreen`, so the l.383 rule alone would list them all as "Window on another Space" (20 of them untitled, which
  the Dock path keeps). The plan already filters with `SLSCopySpacesForWindows` and drops the list when `spaces` is
  disabled (P-19). Whether that filter removes these windows wasn't tested, because the probes ran on our own windows
  only. That check is carried under S0-10, and 21 of the 24 would also be content-check suspects. **2026-11-17:**
  the read ran on that day's set (the 24 had gone with the apps' state). The filter drops 13 of 14 windows; the
  14th reports the active Space (PC-6).
- **Minimized and hidden AppKit windows report `AXDialog` (S0-10, 27.2).** The subrole changes from
  `AXStandardWindow` while a window is minimized or its app is hidden, and changes back after. Chromium, Electron and
  Java windows keep `AXStandardWindow`. The Dock path leaves out untitled dialogs, so a minimized Photos window
  (untitled) was dropped. `WindowCatalogRules.effectiveKind` now takes such a dialog as the standard window it was
  (§R4). The switcher keeps untitled dialogs and wasn't affected.
- **Spaces per display.** Our window on the built-in display reported Space 4011, and on the main display Space 1.
- **`dladdr`'s `dli_sname`** returns the SLS name for a CGS alias (same address), so the image check compares
  `dli_fname` only. `_CGSSetFrontProcessWithOptions` and `CGSPostEventRecordTo` aren't exported; the plan doesn't use
  them.
- **AX freshness.** Our child set its window title every 1 ms; an AX read off main saw a title 1.0 ms old at p95
  (max 7.6 ms), and the read took p50 0.03 ms. The Dock's AX tree showed our minimized window 556 ms after the call.
- **Programmatic `deminiaturize:` activates the app.** On our accessory-policy child, each of the three calls made
  it frontmost until it quit (about 3 s each). Focus went back to the owner's app when the child exited.
- **Harness guard (S0-25 drag, 2026-11-18).** The harness stops posting when the pointer isn't within 4 pt of where
  it last put it. During a drag session the pointer's reported position lagged the posted one by about 16 pt, so the
  first drag run stopped itself with the left button still down (the drop never posted). The button was released
  by one posted left-up at the same point once the Mac had been idle again, and the drag was re-run. Since then each
  run's restore releases any button it pressed and still holds.
- **Symbolic hotkeys at the time of the run:** ids 1, 2 and 6 were enabled. SLS and CGS agreed on all 256 ids.
- **The two self-tests on this Mac (MANUAL-CHECKS L1, L2), 2026-11-14, macOS 27.2 (26B123), debug build at 1dce2c1,
  with the owner's Snaptic quit.** `--selftest-launch`: “ModuleHost built, 5 modules, 0 running”; Dock “live
  observer=0 clickTap=0 keys=0 panel=0 timers=0 leases=0” and Safe Mode “state=paused observer=no leases=0
  captures=0”; every window symbol line `available` (the SLS ones resolved by their SLS name); the window and icons
  poison paths `ok`; the icons shim `available`; the updater gate `notAppBundle`. `--selftest-controls`: “3 Dock verbs,
  20 command lines in Safe Mode, 10 rows” and no problem lines. Both exited 0.

## S0-5: symbols, images and probes (27.2)

| Symbol | Image (`dli_fname`) | Probe, 1,000 × | Time |
|---|---|---|---|
| `CGSHWCaptureWindowList` (= `SLSHWCaptureWindowList`) | SkyLight | Plan's probe window: NULL, 100 of 100 (no answer). Capture-probe window (PC-1): one `CGImage` 64 × 64, signature 0.00 %. Closed or bogus id: NULL | p50 0.32 ms, p95 4.2 ms |
| `_AXUIElementGetWindow` | HIServices | The probe window is in our own `AXWindows` (subrole `AXUnknown`); returns its `windowNumber` | 0.001 ms |
| `GetProcessForPID` | HIServices | Presence only (raise) | — |
| `_SLPSSetFrontProcessWithOptions` | SkyLight | Presence only (raise) | — |
| `SLPSPostEventRecordTo` | SkyLight | Presence only (raise) | — |
| `SLSMainConnectionID`, `CGSMainConnectionID` | SkyLight (same address) | Nonzero and equal | — |
| `SLSCopySpacesForWindows`, `CGSCopySpacesForWindows` | SkyLight (same address) | `CFArray` of one `CFNumber` (1). Empty array for a never-ordered-in window, a closed one, id 0 and a bogus id (no answer) | p50 0.021 ms, p95 0.033 ms |
| `SLSSetSymbolicHotKeyEnabled`, `CGSSetSymbolicHotKeyEnabled` | SkyLight (same address) | Presence only (not called in this run) | — |
| `SLSIsSymbolicHotKeyEnabled`, `CGSIsSymbolicHotKeyEnabled` | SkyLight (same address) | `Bool`; ids 1, 2 and 6 true; SLS and CGS agree for 0–255 | p50 0.021 ms for three ids |
| `KBGetLayoutType` | HIToolbox | `'ANSI'` (one of the known values) | — |
| `LMGetKbdType` | HIToolbox | 109 | — |
| `IsSecureEventInputEnabled` | HIToolbox | 0 (public; exempt from the image check) | — |

All paths are `/System/Library/…/Versions/A/…`: SkyLight under PrivateFrameworks; HIServices under
ApplicationServices; HIToolbox under Carbon.

## S0-15: other Dock preview tools

| App | Bundle id | Team id | Source |
|---|---|---|---|
| DockDoor | `com.ethanbills.DockDoor` | pending: `codesign -dv` at R | Homebrew cask `dockdoor` 1.42.4 (`zap`) |
| DockDoor Pro | `com.ejbills.DockDoorPro` | pending | Homebrew cask `dockdoor-pro` 1.7.6 (`uninstall quit`) |
| HyperDock | `de.bahoom.HyperDock` | pending | An Info.plist listing for version 1.7 (old, not in Homebrew); unverified for current builds |
| Dock Mate | `com.macenhance.dockmate` | pending | Homebrew cask `dockmate` 0.8.7 (`zap`) |
| DockView 2 | `com.macplus-software.com.DockView-2` | pending | Homebrew cask `dockview` 2.6.4 (`zap`) |

Considered, not listed: Dock replacements that draw their own dock and don't preview the system Dock's items
(ActiveDock 2 `com.sergey-gerasimenko.ActiveDock-2`, uBar `ca.brawer.uBar`, DockFix `dk.FIrstForm.DockFix`, Taskbar
`com.fpfxtknjju.wbgcdolfev`, Tungsten Edge `com.caye.macosdockcc.v2`), and Dockside `com.hachipoo.Dockside` (a Dock
utility whose previews weren't confirmed; its app group suggests team `8T2DC9NRXS`). The ids come from public
Homebrew cask metadata. No tool's source was read. With every team pending, K1 matches by bundle id only.

## Carried forward (owner or hardware)

"Gates" is the item that row must pass before (§5). The macOS 26 runs gate R.

| Row | What the owner does | Gates | Blocker |
|---|---|---|---|
| S0-1 | (a) macOS 26: rebuild the probe there and record the list, subroles, `AXURL`, frames and running resolution. (b) Folder and link measured on 27.2.1 in Block 3; no repeat needed there | K2 for (b); R for (a), as §5 allows | yes |
| S0-2 | Hover icons while the harness logs `kAXSelectedChildrenChangedNotification`: Dock left and right; magnification on; auto-hide on; an app run from App Translocation (a quarantined download opened in place). 26 leg too. Done 2026-11-17: bottom and two copies (then PC-5) | K2, K3; R for 26 | yes |
| S0-3 | Ten Dock restarts passed on 27.2.1. Remaining: sleep and wake; lock and unlock; fast user switching (needs a second account); arrangement and resolution changes. Record re-attach time and `NSWorkspace` notifications | A3 | yes |
| S0-4 | Our window on a second desktop Space; our window full screen; a 5K display for the 100-call peak; a run without Screen Recording (result recorded, never used). 26 leg required | B1b, A2b; R for 26 | yes |
| S0-5 | (a) With the probe and capture-probe windows up, open Mission Control and App Exposé and say whether a small black-and-white tile appears. Done on 27.2 (PC-4); left: Mission Control and App Exposé on 26. (b) With permission, the harness turns off one symbolic hotkey; log out and back in; the harness reads it, turns it back on and confirms. 26 leg required | B1b, A2b; R for 26 | yes |
| S0-6 | A harness test panel at candidate levels: hover icons (name label showing), then over a full-screen app's revealed Dock; on two Spaces; confirm focus never moves. Done 2026-11-18: the Dock and its label (Block 2); left: the full-screen Dock and two Spaces (Block 4) | A4a | yes |
| S0-7 | Scripted Dock settings: auto-hide with `autohide-delay` 0; `autohide-time-modifier` 0 and 0.15; magnification with `largesize` 128. Hover and leave; the harness logs frames and selection | K3 | yes |
| S0-8 | Leave the Mac idle 10 min with the harness attached (the display should sleep), then allow 50 scripted raises through the harness's copy of `bringToFront` (calls the raise trio). `pmset -g assertions` and `HIDIdleTime` are logged | B1b, A3 | yes |
| S0-9 | Allow a listen-only mouse tap; click Dock icons 100 times, then 100 more under the harness's load; type in a password field (Secure Event Input); click Safari's, Terminal's and Finder's icons with no windows open (reopen behaviour). The harness logs activation order and the TCC service. Done 2026-11-18: the clicks, the load, Secure Event Input and the activation order (Block 2); left: Safari, Terminal and Finder reopen, and the TCC service, which needs a host with Accessibility but not Input Monitoring (Block 5) | K3, A5 | no |
| S0-10 | Move one window per class to a second Space; one Chrome window full screen; recapture after wake; Sidecar needs an iPad. Done 2026-11-17: minimize and hide per present class, Finder's desktop window (none), Calculator, Photos, an iOS app and a Java app (no PWA or Ghostty installed), tabs in Finder and Terminal, and the Spaces read (then PC-6) | K4 | yes |
| S0-11 | Turn on Stage Manager, make two stages, hover their apps; turn it off | K4 | no |
| S0-12 | In Displays, put the built-in display above the main one, then restore the recorded arrangement. Done 2026-11-17: the Dock on the built-in 2x display and back | K2 | yes |
| S0-13 | While hovering an icon with the harness panel up: Mission Control, App Exposé, Launchpad (or Apps), Spotlight; Stage Manager with two stages; click a full-screen app's icon | K3 | yes |
| S0-14 | Magnification while the harness reads the Dock (Block 3). Done 2026-11-17: hover-20, Mission Control, App Exposé and a launch bounce | A3 | yes |
| S0-15 | Team ids: download each tool's release into its own new, empty folder and run `codesign -dv --verbose=2` on the `.app` without opening it. Confirm HyperDock's current bundle id the same way | K1 ships bundle ids only; teams added at R | no |
| S0-16 | VoiceOver on (⌘F5): move through the Dock (VO-D), reach the harness panel, note announcements; VoiceOver off | K3 | no |
| S0-17 | Repeat the 1,000-call probe batches on macOS 26; compare window order, Spaces and symbolic hotkey state before and after each batch, as in the 27.2 run | R | yes |
| S0-18 | Run the harness from a terminal app without Screen Recording (or turn it off for the host and back on): owner pid for minimized and other-Space windows | K4 | yes |
| S0-19 | Watch the menu bar and screen while the harness takes 50 captures per path of on-screen and minimized windows; report any indicator, "bypass the private window picker" reminder or Remote Desktop alert. tccd CPU is logged | A2a | yes |
| S0-20 | Allow taps: (a) type into a harness key panel and see focus return; (b) with both taps installed, press ⌥⇥ then arrows; (c) turn off Accessibility for the harness host with the tap on, wait 30 s, turn it back on. Done 2026-11-18: (a) and (b) (Block 2); left: (c) (Block 5) | A5 | yes |
| S0-21 | 20 diagonal moves from an icon to the far card of the harness panel, magnification off, then on. Done 2026-11-18 with magnification off (19 of 20, PC-7); PC-7(A) accepted; magnification on in Block 3 | K3 | no |
| S0-22 | Rest the pointer on a harness test app's Dock icon while the harness quits it. Done 2026-11-18 (Block 2) | K3 | no |
| S0-23 | Without Screen Recording (as S0-18); an untitled window on another Space (Block 4); optionally a real app with 50–100 windows | K4, A3 | yes |
| S0-24 | Start a screen share (QuickTime screen recording or a browser meeting) and say whether the harness's `.none` panel appears in it. 26 leg too. Done 2026-11-18 on 27.2 through SCK and `screencapture` (Block 2); left: the 26 leg, and optionally QuickTime or a meeting | A2a; R for 26 | no |
| S0-25 | With the harness panel up: right-click an icon, long-press, click the frontmost app's icon, drag a file onto an icon. The harness logs the Dock's menu notifications. Done 2026-11-18 (two fixes); left: verify dismissal and re-entry with the rebuilt app on 27.2 and 26 | K3 | yes |
| S0-26 | Done 2026-11-17 (Chrome isn't installed, so a Chromium-based browser stood in). PC-3(A) accepted 2026-11-30 | A1b | yes |
| S0-27 | Allow the harness to raise windows of other apps with `kAXRaiseAction` plus activate from its non-activating panel, 10 times, including one on another Space. Done 2026-11-18 on the current Space, 3 ways (Block 2); left: another Space (Block 4) | A4b | no |
| S0-28 | A 1 kHz mouse moving over the harness panel while CPU is logged | A4a | no |
| S0-29 | With taps on: turn off Accessibility for the harness host (as S0-20c), and allow one `SLPSPostEventRecordTo` raise; report any "prohibited from synthesizing events" alert | A5 | yes |
| S0-30 | Click a card in the harness panel once, on 27.2 and on 26.3+ (needs a Mac on 26). Done 2026-11-18 on 27.2 (Block 2); left: 26.3+ | A4a | yes |
| S0-31 | Optional 8 h soak: sleep and wake, a light/dark switch, a display change, another app's screen share, full screen in and out, an app hung across sleep | — | no |
| S0-32 | Install DockDoor (best in a separate macOS account), read every setting's default from its Settings UI, quit and remove it. Its source is never opened | D1 | no |

Run S0-1 and S0-2 as early as possible on 26: their failure changes whether Dock Previews ships. S0-4, S0-5
and S0-17 provide the evidence to qualify private capture on 26. Run M4 and M16 on Apple silicon on 26.

## Owner session

Each block runs with the harness attached and ends with its own restore. Marks: **[hands]** the owner acts;
**[permission]** the owner approves a scripted change, which the script reverts; **[hardware]** needs a device or
OS this host lacks. Blocks 1–6 run in order on this Mac, from least to most disruptive.

The first 27.2.1 preflight timed out before the 45-second idle gate opened. A later hands-off window allowed
the [Block 3 measurements below](#block-3-on-macos-2721). For the remaining pointer checks, use a headed
agent-desktop MCP for hover and right-click. Arrange a manual long press: version 1.3.0 does not deliver split
mouse-down/up. Register the six-window test app from the user's Applications folder and launch it with `fixture 6`.

**Before Block 1:** record the state to restore: `defaults export com.apple.dock /tmp/s0-dock/dock-backup.plist`; a
screenshot of System Settings › Displays › Arrange; the Privacy grants for Accessibility and Screen Recording.

1. **Watch and hover, no settings changed (30 min).**
   - S0-19 [hands]: watch for indicators while 50 captures run per path (5 min).
   - S0-5a [hands]: Mission Control and App Exposé with the probe windows up (2 min). Done 2026-11-14, and the
     App Exposé retest of PC-4's `.transient` window 2026-11-17.
   - S0-2 bottom, two copies; S0-14 hover-20, Mission Control, App Exposé, bounce [hands] (7 min). Done
     2026-11-17.
   - S0-12 Dock on the 2x display and back [hands] (3 min). Done 2026-11-17.
   - S0-26 other apps [hands] (8 min). Done 2026-11-17.
   - S0-10 present classes: minimize, hide, tabs, odd apps; the Spaces read on the 24 windows [hands, permission]
     (5 min). Restore: unminimize, unhide, close the extra apps. Done 2026-11-17, with that day's windows; every
     window restored, every app the harness opened quit, and focus back on the owner's app.
2. **Harness panel and taps (40 min).** S0-6 (Dock and label), S0-25, S0-21 (magnification off), S0-22, S0-30,
   S0-24 [hands]; S0-27 raises of other apps [permission]; S0-9 and S0-20 (a), (b) with taps [hands, permission];
   S0-28 [hardware: 1 kHz mouse]. Restore: the harness removes its taps and panels and exits. Done 2026-11-18,
   except S0-28 (no 1 kHz mouse); every tap and panel removed, the test apps quit, and the pointer and the frontmost
   app put back after each run. S0-21 with magnification on stays in Block 3.
3. **Dock preferences (20 min)** [permission, hands]. Scripted `defaults write com.apple.dock …` plus `killall Dock`
   for: S0-3 `killall Dock` ×10; S0-2 left, right, magnification, auto-hide; S0-7 `autohide-delay` 0,
   `autohide-time-modifier` 0 and 0.15, `largesize` 128; S0-14 and S0-21 with magnification on; S0-1b a folder
   and a link placed in the Dock. Before changing anything, export the current preferences and record the live
   tile list, including minimized windows. Restore the saved values and **delete tested keys that were originally
   absent**: on 27.2.1 `defaults import` alone left those keys set. Restart the Dock, then compare the preferences,
   pinned order, recents, minimized windows and actual Dock position against that session's baseline.
4. **Spaces, full screen, Stage Manager, displays, VoiceOver (35 min)** [hands].
   - Add Desktop 2 in Mission Control: S0-4, S0-10 and S0-23 other-Space legs (8 min).
   - Full screen: our window (S0-4), a Chrome window (S0-10), S0-6 over the full-screen Dock, and S0-13's click on
     its icon (6 min).
   - S0-13 Mission Control, App Exposé, Launchpad, Spotlight while hovering (3 min).
   - Stage Manager with two stages: S0-11, S0-13 (5 min).
   - Displays: built-in above (S0-12), then an arrangement and a resolution change (S0-3) (6 min).
   - VoiceOver: S0-16 (5 min).
   - Restore: windows back from Desktop 2, then remove it; exit full screen; Stage Manager off; the recorded
     arrangement and resolution; VoiceOver off.
5. **Permissions (15 min)** [hands]. S0-4, S0-18 and S0-23 without Screen Recording (an ungranted terminal, or the
   host's switch off); S0-20c and S0-29 with Accessibility off for 30 s [permission for the one
   `SLPSPostEventRecordTo` call]. Restore: both switches back on, and the harness confirms preflight and trust.
6. **Session events (30 min, 10 of them idle).** S0-8: 10 min away from the Mac, then 50 scripted raises
   [permission]. S0-3: sleep and wake, lock and unlock, fast user switching [hands; a second account, removed after if it
   was made for this]; S0-10 recapture after wake. Last, S0-5b: one symbolic hotkey off [permission], log out and in [hands], then the harness
   turns it back on and confirms all 256 ids match the record from before.
7. **Elsewhere, separate sittings** [hardware].
   - Apple silicon Mac on macOS 26: S0-1, S0-2, S0-4, S0-5, S0-17, S0-24 and S0-25, and the [release checks](MANUAL-CHECKS.md#release-sessions), including M4, M16 and the 0.4.0 upgrade (M30). S0-30 needs 26.3 or later.
   - A 5K display: the S0-4 peak (10 min).
   - An iPad: Sidecar for S0-10 (10 min).
   - S0-32 DockDoor black box, in a separate account (20 min).
   - S0-15 `codesign -dv` on downloads (10 min).
   - S0-31 (optional): 8 h soak, with system sleep and wake recorded on the Mac running Snaptic.

**Time:** Blocks 1–6 take about 2 h 50 min on this Mac. Budget Block 7 separately for the Apple silicon macOS 26 session and peripherals.

### Block 3 on macOS 27.2.1

2026-11-30, build 26B131, installed Snaptic with the changes in `931d7b2`. The headless agent-desktop MCP
verified six visible fixture windows. Snaptic's own report said Dock Previews was running, unpaused and attached.

| Check | What was observed | Result |
|---|---|---|
| S0-3: ten restarts | Sent SIGTERM to the current user's Dock. Each trial got a new PID; a fresh Snaptic report said “Observer attached: yes” and its re-attach count advanced by exactly one, 0 → 10. The first complete trial took under 1.7 s. On trials 2–10 the confirmation was read 1.373–1.435 s after the signal. These are upper bounds on attachment time, including reading the report. The probe saw all ten PID changes through KVO on `runningApplications` and no Dock launch or termination notifications. Silent re-attaches stayed at zero. | **Pass** for observer recovery; M8 still needs a visible preview within 2 s. |
| S0-1(b): folder and web link | Two temporary preference entries produced two real Dock tiles. The folder reported `AXFolderDockItem` and its expected file URL. The web link reported `AXURLDockItem`; reading `AXURL` returned `kAXErrorNoValue` (−25212). Neither reported a running app. | **Pass**; the existing rules classify these as folder and other. |
| S0-2/S0-7: positions at rest | With magnification off, the left Dock list began at AX x = −1718 on the built-in display (left edge −1728); the right list began at x = 2501 on the main display (right edge 2560). On the bottom Dock with `largesize = 128`, the fixture tile began at y = 1356.1. With auto-hide delay 0 and each time modifier (0 and 0.15), the list settled at the screen edge y = 1440, the tile at y = 1445, and selection was empty. | Rest positions recorded. Hover notifications, the panel anchor, reveal and dismissal still need pointer input. |
| S0-25: fixture menu | The MCP refused hover (`POLICY_DENIED`, nothing delivered). It opened the real menu with `AXShowMenu` and closed it with `AXCancel`; a subsequent complete menu read confirmed dismissal. The preview-show counter stayed at 78 throughout. | Physical right-click, long press and re-entry remain **pending**. S0-14's magnified hover timings and S0-21's 20 magnified diagonals also remain pending. |

The separate observer-rebuild counter rose from 275 before the trials to 471 after the settings changes and
1040 after restore; it was still 1040 on the next report. The trigger for that burst was not traced. Those
rebuilds are separate from attaching to a replacement Dock PID.

**Restore verified:** all tested keys, the 29 pinned app entries in order, the empty pinned-others list and
the recent-app preferences matched the backup. The only difference in the full domain was the Dock's analytics
timestamp. The fixture was removed, the clipboard and original Snaptic settings page were restored, and the
original minimized window was back in its slot. All 39 original tile names were present; macOS reordered five
unpinned app entries after restarting. The Dock was visible at the bottom with size 62 and magnification off.

### Headed Dock checks on 88965d0

2026-12-01, Apple silicon, macOS 27.2.1 (26B131). The locally packaged release build ran beside the unchanged installed bundle. The headed agent-desktop 1.3.0 MCP drove the pointer. The test app had six disposable windows; Snaptic's preview delay was 0.20 s. A separate observer checked the Dock selection, the candidate's on-screen status-level window and its Accessibility card labels. Coordinates below are global screen points with the origin at the top left.

| Check | Observation |
|---|---|
| M7: first hover and switching apps | With a 200 ms delay, the six-window panel was fully opaque within 553 ms of requesting the first hover. Three slides to a neighbouring two-window fixture and three slides back updated the cards in at most 96 ms each (96/69, 78/88, 70/84 ms there/back). AX identified the neighbour’s own window cards and the original panel returned to six-window width. The animated auto-hide exception below still blocks sign-off. |
| M8: restart to visible cards | The preview was absent before sending SIGTERM to the current Dock. The new process exposed the test tile at 816 ms. On the first hover its 1,764 × 231 pt window was visible at 91% opacity at 1,259 ms from the signal. **Pass** on this Mac. |
| S0-25/M36: right-click | With the cards already up, a headed secondary click opened the fixture's Dock menu and the preview disappeared. After Escape, 31 samples over 1.62 s saw neither a preview nor pointer movement. Leaving the Dock, confirming deselection, and returning showed the same app's cards. A first quick re-entry without confirming deselection did not show a panel; four additional quick trials returned it. No physical long press was observed while the fixture was parked; that half remains untested. |
| M11: placement | At magnification size 128 the window was above the bottom Dock at (788, 1121; 1764 × 231), right of the left Dock at (−1677, 504; 596 × 605), and left of the right Dock at (2989, 131; 596 × 605). Each stayed fixed after a 3 pt move on the icon and after moving into the panel, then dismissed on exit. These are WindowServer coordinates; no per-side diagnostics reports were saved. |
| S0-7/M12: auto-hide | Bottom Dock, delay 0, magnification 128. With time modifier 0, the cards appeared and stayed in the same frame with the pointer inside as the Dock hid. With modifier 0.15, the initial reveal and two of four follow-ups showed **no panel**, even though the Dock selected the running fixture under the pointer. Both successful follow-ups kept their panel when the Dock hid and dismissed it on exit. **Release blocker.** |
| S0-14: magnified sweep | Used the 20 tiles’ at-rest centers, then verified each intended AX selection during motion. All 20 notified in 1.89 s; notification p50/p95/max 4.06/8.00/8.05 ms. Of 209 background selection reads, p50/p95/max were 0.15/2.14/5.28 ms (item batches: 0.12/0.20/4.39 ms). The test harness’s main-loop lateness was 0.73 ms p95, 1.94 ms max; this is not a sample of Snaptic’s own main thread. |
| S0-21: magnified far card | On the bottom Dock the fixture tile was near the right edge. For each of 20 trials, AX verified a fixture window card at the far-left target before starting. Headed moves crossed about 1,400 pt over 0.39–0.70 s, using both straight and flatter-start paths. The far card still belonged to the fixture on **9/20** arrivals; on ten misses the panel was gone, and on one a different, smaller panel was fading. PC-7's accepted single flat-start miss was measured without magnification. |

**Replay the auto-hide failure:** let the Dock retract with the pointer outside. Move to the bottom edge under the fixture, let the Dock reveal, move into the magnified icon and hold still. Repeat after entering and leaving a successful preview. In the four follow-ups the same tile was selected under the same pointer position (2303, 1361); one immediate move and one move after a 0.4 s delay failed to show cards within 1.7 s. This establishes the symptom, not its cause. For the diagonal regression, repeat on the same wide six-card panel; verify the target card's identity, not just that some panel is still visible.

**Restore verified:** both test apps quit and the original installed Snaptic was running again. The six Dock keys changed for the session were removed (all six were absent before testing). The pinned and recent entries, the 39 live tiles in order, the minimized-window list and the original Dock frame all matched the baseline. Only the Dock analytics timestamp changed. Snaptic’s saved preferences matched except for its launch history and update-check time after relaunch. The clipboard was not used.

### Dock reveal and far-card retest

**Why reveals failed.** In a diagnostic run of the old policy, four of six animated reveals selected the fixture but never showed a panel. The Dock sent one Accessibility notification while its tile was still 5 pt beyond the screen edge. When the pointer moved from the edge into the now-visible tile, Snaptic treated it as leaving the Dock. There was no second notification. The fix re-reads the current selection during that animation, off the main thread, and requires the same app and a real visible frame before showing.

**Why diagonals failed.** A one-point pointer correction could obscure the direction of the preceding move. The Dock could also report the next tile before Snaptic received that mouse move. Each newly selected neighbour discarded the previous neighbour's 120 ms hold. A shallow path into an overlapping magnified tile could therefore swap away the original app. Snaptic now samples the pointer at selection time and carries inward motion across tiles for the visible panel. PC-7's immediate sideways switch and its 50/120 ms timings are unchanged.

**Final candidate:** `1b93a42`, 2026-12-01, Apple silicon on macOS 27.2.1 (26B131). The headed agent-desktop MCP drove the local universal release build. The test checked the on-screen window, the Dock's selection, and the far card's Accessibility button and app label. A preliminary run saw all 12 panels, but a single first-launch read did not identify the cards on one. The final run sampled both window visibility and card identity within the same 1.7 s deadline, without a second hover.

| Check | Result on the final candidate |
|---|---|
| S0-7 / M12: retract, reveal, enter, leave | Bottom Dock, delay 0, magnification 128. The correct cards appeared on **13/13** animated reveals (modifier 0.15) and **5/5** instant reveals (modifier 0), mixing immediate entry with a 0.4 s pause. With the pointer inside the panel, the Dock retracted below the 1440 pt screen (tile y = 1445) and cleared its selection; the same window, frame and far card remained on **16/16** entries. All 18 exits dismissed the panel, including one direct exit from the tile per modifier. |
| S0-21: magnified far card | **20/20**, up from 9/20. The headed pointer crossed 1,459–1,491 pt in 385–719 ms on straight and flatter-start paths. Before and after each move the far-left target was a window button belonging to the original six-window fixture. The on-screen window ID and frame also matched on all 20. |
| M7: ordinary hover and sideways switch | With a 200 ms hover delay and magnification off, three round trips between the six-window and two-window fixtures changed to the correct cards in 112/81, 70/88 and 92/94 ms (there/back). These are observed upper bounds, including sampling. |
| S0-25 / M36: right-click | The fixture’s Dock menu opened and the cards disappeared. After Escape, 25 samples over 1.63 s saw no preview and no pointer movement. Leaving, confirming deselection and re-entering brought back the same app’s cards. The physical long-press case remains open. |

**Restore:** the candidate and fixtures quit; the installed Snaptic and the previous foreground app were back. The full Dock preferences, all 29 pinned apps, recents, minimized windows and all 38 live tiles in order matched the pre-test snapshot. The pointer returned within 0.23 pt. Only Snaptic’s normal launch-history value changed after relaunch; the clipboard was not used.

**Build verification:** 2,366 tests passed, strict lint passed with the YAML rules enabled, and the local release bundle and both executable slices (arm64 and x86_64) declare macOS 26.0. This session does not qualify macOS 26 or native Intel hardware.
