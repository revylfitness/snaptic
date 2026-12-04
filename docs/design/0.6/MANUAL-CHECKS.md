# Clock 0.6.0 release checks

Build 600 is a release candidate. Keep the public update on 0.5.1 until the platform checks and the checks on the signed downloads below pass. Record the OS build, revision or artifact hash, result, and date for new observations. Keep raw desktop captures and machine connection details in the test lab.

| Checked on isolated previews | Result |
| --- | --- |
| macOS 26.6.2 and 27.2.1 | The same host binary ran on both systems. Medium, Large and Extra Large widgets displayed the time. The final builds had one desktop clock and an active widget with normal sharing. |
| Move and presentation | A staged move on 27 was discarded with Escape and saved with Return. Hide All removed a desktop clock and its drag handle; a placed widget remained visible. Private Only refused a virtual screen across relaunch. |
| Recovery and the host stopping | Malformed preferences offered explicit repair on 26. On 27, two clocks kept advancing after a normal quit. In Safe Mode both eventually paused; their repaint times differed. |
| Tests and packaging | 2,376 Swift tests and the packaged guest self-tests passed on the local source. The ad hoc rehearsal opened the ZIP and mounted DMG. It rejected an unexpected executable path, a widget symlink, a version mismatch and wrong widget entitlements. |
| Updater | On 27 an isolated Sparkle feed installed fixture 601 over 600 and preserved a styled widget. Returning to 600 preserved it too. The release signing identity and production feed were not used. |
| Platform timing | Earlier fixture four-hour soaks passed on both OS versions. They are not timings for this packaged release. Unassisted backward time/zone changes sometimes left stale numerals. |

Before tagging the release:

- Run the pull-request build on Xcode 26.6 and the feature-branch package and update-feed rehearsal. Both must pass.
- On macOS 26 and 27, use real sleep and full wake. Check time, date and night color against the first visible minutes. Preserve missing or late frames. Outstanding natural Pacific edges are midnight and 06:00 on 26, and 22:00 on 27.
- Use a wired monitor and a separate screen-share viewer. Verify the viewer sees the desktop clock in Normal, loses it in Hide All, and still sees it when deliberately sharing the allowed monitor in Private Only. Repeat with a different unapproved display, mirroring, a recording and a single-window share. Check placed widgets separately.
- With two real screens check Move save/cancel, unplug and reattach, Finder input and keyboard/VoiceOver activation. Check system appearance and compare 15 minutes with one Large desktop clock against the disabled module for unexpected recurring work.
- Verify registration, time and styles in placed widgets on both OS versions, with a running and stopped host, through time-zone changes, and after a full wake. Record observed lag instead of promising an instant repaint.

For the protected release, tag the accepted commit on main. Approve the release signing environment first. Hold the separate appcast publication approval while checking the signed, notarized ZIP and DMG from that run. Record their SHA-256 values, validate the notarization tickets and attestations, and install those exact artifacts on dedicated 26 and 27 systems. Check the production widget, privacy controls, 0.5.1 upgrade and downgrade. After publication, verify the public feed installs the accepted build. The standalone BigClock is not removed by this release.
