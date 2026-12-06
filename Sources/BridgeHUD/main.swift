import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    // SIGUSR1/SIGUSR2 toggle forced hidden/visible for CPU measurements. The VisibilityMonitor handles them while a
    // HUD window exists; without one (no built-in screen, lid closed) their default action would end the app.
    signal(SIGUSR1, SIG_IGN)
    signal(SIGUSR2, SIG_IGN)

    if let id = Bundle.main.bundleIdentifier,
       NSRunningApplication.runningApplications(withBundleIdentifier: id)
        .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
        Log.write("already running")
        exit(0)
    }
    Log.trimAtLaunch()

    let controller = AppController()
    app.delegate = controller
    controller.start()
    app.run()
}
