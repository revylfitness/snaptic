# Clock 0.6.0 release checks

Build 600 adds one desktop clock on the system’s main display. Show Normally can appear in a capture of that desktop; Hide All removes the desktop window. Neither setting changes a placed widget. Test this scope on an isolated Mac desktop. It does not need a wired monitor or an allowlist of private displays.

| Evidence from the earlier multi-monitor preview | What was observed |
| --- | --- |
| macOS 26.6.2 and 27.2.1 | The same preview binary ran on both. Medium, Large and Extra Large widgets displayed the time. |
| Move and presentation | On 27, Escape discarded a drag and Return saved it. Hide All removed the clock and its drag handle while a placed widget remained visible. These observations predate the change to one desktop window. |
| Recovery and host quit | Damaged preferences offered explicit repair on 26. On 27, two widgets continued advancing after quitting Snaptic. Safe Mode eventually paused both. |
| Update and timing | An isolated Sparkle update preserved widget styling. Earlier fixture soaks passed on both systems. Some backward time or zone changes left stale digits; macOS controls widget refresh timing. |

## Main-display candidate

Record the system, revision or binary hash, date and result for each new check. Keep raw recordings in the test lab. A missing image or refused sleep request is not a passing observation.

- Run the Swift suite and strict lint. Test main-display changes, selection of a preset after a drag, old restricted settings and damaged records, and backup import without granting permission to display the clock.
- In Both mode, capture a desktop with a placed widget. Check the actual frames: one desktop clock in Show Normally, no clock or move handle in Hide All, and one desktop clock again after restore. The widget must stay visible in all three states. Verify Move save/cancel and ordinary Finder input on the main display.
- Check widget styles and time on macOS 26 and 27 with the host running and stopped, including wake and time-zone changes. Compare the minute, date and night color after full system wake. The earlier fixtures missed natural Pacific midnight and 06:00 on 26 and 22:00 on 27; preserve those limitations. Check keyboard and VoiceOver operation, system appearance, and 15 minutes of idle work with one Large clock against Clock off.
- Require the Xcode 26.6 pull-request build **and** the feature-push ZIP/DMG and Sparkle rehearsal on the accepted revision. A skipped PR rehearsal is not the feature-push result.

## Signed downloads and publication

Tag the accepted commit on main and use the protected release signing environment. Before approving the separate appcast publication, verify the signed ZIP and DMG from that run: record both SHA-256 hashes, verify their signatures, notarization tickets and attestations, and install those exact downloads on isolated 26 and 27 systems. Check the production widget, sharing controls, and upgrade and downgrade against 0.5.1. After publishing, confirm the GitHub release, public Sparkle feed and delivered build. The standalone BigClock app remains installed.
