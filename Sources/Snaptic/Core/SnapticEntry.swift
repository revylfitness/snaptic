import AppKit
import SnapticKit
import SnapticShims

/// Process entry point (PLAN §3.2). Helper modes (display guard, virtual display host,
/// self-test, command-line client) are dispatched before AppKit starts and skip the app
/// self-checks; app mode validates its arguments and environment first.
enum SnapticEntry {
    static func run(_ arguments: [String]) {
        // Startup step 1: a reader that went away must never kill Snaptic.
        signal(SIGPIPE, SIG_IGN)

        switch KitArgs.mode(arguments: arguments) {
        case .displayGuard: DisplayGuardMain.run(arguments)
        case .virtualHost: VirtualHostMain.run(arguments)
        case .selftestHelpers, .selftestChild, .selftestControls, .selftestControlServer, .selftestLaunch:
            SelfTest.run(arguments)
        case .cli: CLIClient.run(arguments)
        case .app: break
        }

        // Toolchain self-check: exercises cross-module `package` access and the
        // Objective-C shim in every build configuration and architecture.
        _ = KitProbe.selfCheck()
        _ = SNEncoding.normalizedEncoding("c24@0:8@16")

        // Startup step 2: argument and environment validation (R5.7).
        let options: AppLaunchOptions
        switch KitArgs.parseApp(Array(arguments.dropFirst())) {
        case .success(let parsed): options = parsed
        case .failure(let error): refuse(error.message)
        }
        let environment = ProcessInfo.processInfo.environment
        let denied = KitArgs.deniedEnvironmentVariables(environment)
        if !denied.isEmpty {
            let names = denied.prefix(8).map { TextSanitizer.clean($0, maxScalars: 64) }.joined(separator: ", ")
            refuse(L("Snaptic doesn’t start with these environment variables set: ") + names
                   + L(". Unset them, or open Snaptic from Finder."), showAlert: true)
        }
        if let refusal = accountRefusal(environment: environment) { refuse(refusal, showAlert: true) }
        redirectStandardStreams()

        // Snaptic runs as a menu-bar ("accessory") app: no Dock icon, no main window.
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate(launch: options)
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            app.run()
            withExtendedLifetime(delegate) {}
        }
    }

    /// Startup step 2's account checks, shared with `--selftest-launch` so CI runs them on the release binary (app
    /// mode itself never runs in CI). nil: Snaptic may start.
    static func accountRefusal(environment: [String: String]) -> String? {
        guard let home = AccountPaths.home else {
            return L("Snaptic couldn’t look up your account’s home folder.")
        }
        guard KitArgs.homeMatches(environmentHome: environment["HOME"], accountHome: home) else {
            return L("HOME doesn’t match your account’s home folder, so Snaptic won’t start.")
        }
        return nil
    }

    /// Explains on stderr (before it is redirected) and exits 64. App mode only, with
    /// `showAlert`: also an alert when nobody reads stderr (opened from Finder, Dock or
    /// `open`, so stdin isn't a terminal); otherwise Snaptic would just not appear (W14).
    static func refuse(_ message: String, showAlert: Bool = false) -> Never {
        let line = "Snaptic: " + message + "\n"
        line.withCString { pointer in _ = Darwin.write(2, pointer, strlen(pointer)) }
        if showAlert && isatty(STDIN_FILENO) == 0 { presentRefusal(message) }
        exit(KitArgs.exitUsage)
    }

    private static func presentRefusal(_ message: String) {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            app.activate()
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = L("Snaptic can’t start")
            alert.informativeText = message
            alert.addButton(withTitle: L("Quit"))
            _ = alert.runModal()
        }
    }

    /// stdout and stderr go to /dev/null in app mode (R5.7): nothing Snaptic or a
    /// framework prints can leak to whoever launched it.
    private static func redirectStandardStreams() {
        let fd = open("/dev/null", O_WRONLY | O_CLOEXEC)
        guard fd >= 0 else { return }
        _ = dup2(fd, STDOUT_FILENO)
        _ = dup2(fd, STDERR_FILENO)
        if fd > STDERR_FILENO { close(fd) }
    }
}

/// Paths derived from the account database, never from HOME (PLAN §3.2).
enum AccountPaths {
    /// The account's home folder from getpwuid_r, or nil.
    static var home: String? {
        var record = passwd()
        var result: UnsafeMutablePointer<passwd>?
        var size = sysconf(Int32(_SC_GETPW_R_SIZE_MAX))
        if size <= 0 || size > 1 << 20 { size = 16_384 }
        var buffer = [CChar](repeating: 0, count: size)
        // `pw_dir` points into `buffer`, so it's copied out while the buffer is still borrowed. Passing `&buffer`
        // gives the call a pointer that is valid only during the call, and an optimized build may free the array
        // right after it: 0.3.1 then read freed memory here and refused to start.
        let path: String? = buffer.withUnsafeMutableBufferPointer { storage in
            guard let base = storage.baseAddress,
                  getpwuid_r(getuid(), &record, base, storage.count, &result) == 0, result != nil,
                  let directory = record.pw_dir else { return nil }
            return String(cString: directory)
        }
        guard let path, path.hasPrefix("/") else { return nil }
        return path
    }

    static var supportName: String {
        Bundle.main.bundleIdentifier == "org.snapticqa.ClockPreview" ? "Snaptic Clock Preview" : "Snaptic"
    }
    static func supportPath(home: String) -> String { home + "/Library/Application Support/" + supportName }

    /// ~/Library/Application Support/Snaptic, created 0700 if missing.
    static func supportDirectory() -> String? {
        guard let home else { return nil }
        let path = supportPath(home: home)
        var info = stat()
        if lstat(path, &info) != 0 {
            guard mkdir(path, 0o700) == 0 || errno == EEXIST else { return nil }
            guard lstat(path, &info) == 0 else { return nil }
        }
        // Never a symlink planted by someone else; only our own directory.
        guard (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == getuid() else { return nil }
        return path
    }
}
