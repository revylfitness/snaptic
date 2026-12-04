# Snaptic 0.6.0 — Clock

Clock brings the BigClock face to Snaptic on Apple silicon Macs running macOS 26 or later. It starts off on a new install and when upgrading. Open **Settings → Clock → Use Clock** to show the first clock at the top left of the main desktop.

- Choose **On the Desktop**, **As a Widget**, or **Both**. Use **Edit Widgets** on the desktop to add a Medium, Large, or Extra Large Snaptic Clock. Each widget keeps its own style, color, font, background, time format, fill, tilt, date and night setting.
- Choose a desktop size, position and layout, or use **Move Clock…** and drag. **Done** saves the position; **Cancel** or Escape discards the move.
- Before sharing or recording, choose **Hide All** to remove desktop clocks, or **Only on Private Displays** to keep the clock on verified monitors you select. Anyone viewing an allowed monitor can see its clock. These settings do not hide independently placed widgets. Choose **Show Normally** afterward.
- Add Clock to the Snaptic menu in **Settings → Menu Bar** if you want quick access. With command-line control enabled, use `snaptic clock status --json` or `snaptic clock show desktop|widget|both`.

Opening an inactive widget only opens its settings. **Enable Widget** is a separate action. macOS decides when placed widgets refresh; they can lag after a time-zone change. Quitting Snaptic closes desktop clocks but keeps active widgets enabled.

The standalone BigClock app and its placed widgets can remain in use. To switch, add the Snaptic widget where you want it before removing the old one.

**Compatibility:** Apple silicon and macOS 26 or later. Intel Macs and Macs running Sonoma or Sequoia can continue using [Snaptic 0.4.0](https://github.com/revylfitness/snaptic/releases/tag/v0.4.0).
