import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    if let id = Bundle.main.bundleIdentifier,
       NSRunningApplication.runningApplications(withBundleIdentifier: id)
        .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
        Log.write("already running")
        exit(0)
    }

    let controller = AppController()
    app.delegate = controller
    controller.start()
    app.run()
}
