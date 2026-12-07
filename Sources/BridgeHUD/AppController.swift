import AppKit
import ServiceManagement
import HUDCore

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var config: Config = .default
    private var statusItem: NSStatusItem?
    private let home = NSHomeDirectory()
    private var hud: HUDWindowController?
    private var monitor: VisibilityMonitor?
    private var webWatcher: FileWatcher?
    private var configWatcher: FileWatcher?
    private var hookListener: HookListener?
    private var coreState = CoreState()
    private var alertPanel: AlertPanelController?
    private var alertQueue = AlertQueue()
    /// Lock state lives here, not in the VisibilityMonitor: alerts matter most when there is no HUD window at all.
    private var screenLocked = false
    private var scanner: TranscriptScanner?
    private var tokensToday = 0
    private var tokensMax7 = 0
    private var scanTimer: Timer?
    private var pruneTimer: Timer?
    private var carryOn: CarryOnController?
    private var schedule: ScheduleController?
    private var fixture: FixtureController?
    private let editPanel = EditPanelController()
    private let inputPanel = InputPanelController()
    private let hotKey = HotKey()
    private var termSource: DispatchSourceSignal?
    private var memo: MemoController?
    private var captures: CaptureController?
    private var log: LogController?
    private var debrief: DebriefController?
    private var briefing: BriefingController?
    private let shelf = ShelfPanelController()
    private let keepPanel = KeepPanelController()
    /// The classic menu, for a right click on the icon: it works even when the page files cannot be shown.
    private var statusMenu: NSMenu?
    private var themeMenu: NSMenu?
    private var widgetMenu: NSMenu?
    /// The theme, the widgets that are off and their sizes (state file), and the user's own themes (themes.json).
    private var look = Look()
    private var ownThemes: [String: Any] = [:]

    func start() {
        let data = try? Data(contentsOf: Paths.configFile(home: home))
        let loaded = Config.load(from: data)
        config = loaded.config
        if let problem = loaded.problem { Log.write("config problem: \(problem)") }
        look = LookStore.load(from: Paths.stateFile(home: home))
        ownThemes = LookStore.customThemes(at: Paths.themesFile(home: home))
        installStatusItem(problem: loaded.problem)
        // `pkill BridgeHUD` (the install script) ends the app the way Quit does: an open edit is saved.
        signal(SIGTERM, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { NSApp.terminate(nil) }
        term.resume()
        termSource = term
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(screenDidLock), name: .init("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(screenDidUnlock), name: .init("com.apple.screenIsUnlocked"), object: nil)
        startCoreTimers() // the scanner must exist before the HUD: one that starts uncovered scans at once
        let carryOn = CarryOnController(home: home) { [weak self] value in self?.hud?.sendIfChanged("carryon", value) }
        carryOn.setProjects(config.projects)
        self.carryOn = carryOn
        let schedule = ScheduleController(memoCount: { [weak carryOn] in carryOn?.memoCount ?? 0 }) { [weak self] key, value in
            self?.hud?.sendIfChanged(key, value)
        }
        self.schedule = schedule
        carryOn.onMemosChanged = { [weak schedule] in schedule?.memosChanged() }
        let memo = MemoController(home: home, pageSetting: config.notionPage)
        self.memo = memo
        memo.onChange = { [weak schedule] in schedule?.memosChanged() }
        schedule.buttons = { [weak memo, weak carryOn] in
            (unsent: memo?.unsentCount ?? 0, canStart: carryOn?.currentProject != nil, memos: memo?.recentRows ?? [])
        }
        let log = LogController(home: home) { [weak self] value in
            self?.hud?.sendIfChanged("log", value)
            self?.shelf.send(log: value)
        }
        self.log = log
        let debrief = DebriefController(home: home) { [weak self] value in self?.hud?.sendIfChanged("debrief", value) }
        self.debrief = debrief
        log.onWrite = { [weak self] in
            guard let self else { return }
            self.showInput(kind: self.inputPanel.recordKind)
        }
        log.onRecordsChanged = { [weak self] in self?.debrief?.setRecords(self?.log?.records ?? []) }
        let briefing = BriefingController(home: home) { [weak self] value in self?.hud?.sendIfChanged("briefing", value) }
        briefing.memos = { [weak memo] in memo?.recentItems ?? [] }
        briefing.records = { [weak log] in log?.records ?? [] }
        self.briefing = briefing
        schedule.onBriefing = { [weak briefing] own, events, settled in
            briefing?.scheduleChanged(own: own, events: events, settled: settled)
        }
        carryOn.onProjectShown = { [weak self] in self?.syncProject() }
        syncProject()
        inputPanel.onSave = { [weak self] kind, text, project in self?.saveEntry(kind, text, project: project) ?? false }
        inputPanel.onRewrite = { [weak self] target, kind, text in self?.changeEntry(target, to: (kind, text)) ?? false }
        inputPanel.onRemove = { [weak self] target in self?.changeEntry(target, to: nil) ?? false }
        // A closing input window may hand the keyboard to the HUD panel when the HUD's button called it up.
        inputPanel.onClose = { [weak self] in self?.hud?.releaseKeyIfHeld() }
        inputPanel.prepare()
        registerHotKey()
        let fixture = FixtureController(home: home, setting: config.fixtureFeed) { [weak self] value in
            self?.hud?.sendIfChanged("fixture", value)
        }
        self.fixture = fixture
        fixture.setEnabled(!look.hidden.contains("fixture"))
        let captures = CaptureController(home: home, keepDays: config.captureKeepDays, copyOnShoot: config.captureCopy) { [weak self] value in
            self?.hud?.sendIfChanged("captures", value)
            self?.shelf.send(captures: value)
        }
        self.captures = captures
        captures.onKeepRequested = { [weak self] file in self?.askKeep(file) }
        shelf.onMessage = { [weak self] msg in self?.handleShelf(msg) }
        shelf.onOpenChange = { [weak self] open in
            self?.updateCapturesVisible()
            if !open { self?.hud?.releaseKeyIfHeld() }
        }
        shelf.send(note: loaded.problem ?? "")
        shelf.send(look: LookStore.payload(look), themes: ownThemes)
        keepPanel.onClose = { [weak self] in self?.hud?.releaseKeyIfHeld() }
        refreshHUD()
        fixture.start()
        memo.start()
        captures.start()
        log.start()
        startHookListener()
        applyLaunchAtLogin()
        configWatcher = FileWatcher(paths: [Paths.configDir(home: home)], latency: 0.2) { [weak self] in
            self?.configFileChanged()
        }
    }

    /// Started once at launch; it belongs to the app, so it survives window re-creation.
    private func startHookListener() {
        let listener = HookListener(socketPath: Paths.socket(home: home).path) { [weak self] signal in
            guard let self else { return }
            let effects = self.coreState.apply(signal)
            Log.write("hook \(signal.event) session=\(signal.sessionID.prefix(8)) phase=\(self.coreState.display().phase.rawValue)")
            self.pushCore()
            for effect in effects { self.handle(effect) }
        }
        do {
            try listener.start()
            hookListener = listener
        } catch {
            Log.write("hook listener failed to start")
        }
    }

    @objc private func screenDidLock() {
        screenLocked = true
        inputPanel.close() // nothing is typed into a locked screen; the line stays for the next time
        keepPanel.close()
        shelf.close()
    }
    @objc private func screenDidUnlock() { screenLocked = false }

    /// The shortcut is the system's own hot key: no permission, and the app learns only that it was pressed.
    private func registerHotKey() {
        if config.hotkey != nil, HotKeySpec.parse(config.hotkey) == nil { Log.write("hotkey setting ignored") }
        let spec = HotKeySpec.from(setting: config.hotkey)
        log?.setHotkey(spec.label)
        if HotKey.isSystemShortcut(spec) { Log.write("hotkey same as a system shortcut") }
        let registered = hotKey.register(spec) { [weak self] in self?.showInput(kind: nil) }
        Log.write(registered ? "hotkey registered" : "hotkey refused")
    }

    /// `kind` nil is the shortcut: it opens the window with the last kind used, or closes it when it is open.
    private func showInput(kind: EntryKind?) {
        guard !screenLocked else { return }
        let projects = carryOn?.projectNames ?? []
        let current = carryOn?.currentProject?.name
        if let kind {
            inputPanel.show(kind: kind, projects: projects, current: current)
        } else {
            inputPanel.toggle(projects: projects, current: current)
        }
    }

    /// A row of the Log or of the memo list was pressed: the input window opens on that line, to rewrite or remove it.
    /// When the row names nothing any more, the keyboard the click may have left with the HUD goes back.
    private func editEntry(_ msg: [String: Any]) {
        var target: InputPanelController.EditTarget?
        if let id = msg["id"] as? String, !screenLocked {
            if msg["type"] as? String == "log.edit" {
                target = log?.record(for: id).map { .record($0.record, project: $0.project) }
            } else if let memo, let item = memo.item(for: id) {
                target = .memo(key: id, text: item.text, inNotion: memo.reachesNotion(item))
            }
        }
        if let target { inputPanel.edit(target) } else { hud?.releaseKeyIfHeld() }
    }

    /// The line the input window was opened on is rewritten (`replacement` nil: removed). A record changes in its
    /// project's journal file; a memo in the HUD's list, and in Notion when Notion's line can be reached.
    private func changeEntry(_ target: InputPanelController.EditTarget, to replacement: (kind: EntryKind, text: String)?) -> Bool {
        switch target {
        case .record(let record, let project):
            return log?.change(record, project: project, to: replacement) ?? false
        case .memo(let key, _, _):
            guard let memo else { return false }
            return replacement.map { memo.rewrite(key: key, text: $0.text) } ?? memo.remove(key: key)
        }
    }

    /// A memo goes to the Notion queue; a record goes to the end of its project's journal file.
    private func saveEntry(_ kind: EntryKind, _ text: String, project: String?) -> Bool {
        if kind == .memo { return memo?.add(text) ?? false }
        guard let project else { return false }
        do {
            try Journal.append(Journal.line(kind: kind, text: text, at: Date(), calendar: .current),
                               to: Journal.file(home: home, project: project), project: project)
            Log.write("journal saved kind=\(kind.rawValue)")
            log?.reload()
            return true
        } catch {
            Log.write("journal save failed")
            return false
        }
    }

    /// "보관" was pressed on a capture: ask for a name and a project. Enter alone keeps it as it is.
    private func askKeep(_ file: URL) {
        guard !screenLocked else { return }
        keepPanel.show(projects: carryOn?.projectNames ?? []) { [weak self] name, project in
            self?.captures?.keep(file, name: name, project: project)
        }
    }

    /// What was pressed in the menu bar list: its menu rows, a drag, or a capture action.
    private func handleShelf(_ msg: [String: Any]) {
        switch msg["type"] as? String {
        case "menu.reload": reloadHUD()
        case "menu.places": resetMoves()
        case "menu.config": openConfigFolder()
        case "menu.quit": quit()
        case "look.theme":
            if let name = msg["name"] as? String { setLook(LookStore.choosing(name, in: look)) }
        case "look.widget":
            if let id = msg["id"] as? String, let on = msg["on"] as? Bool { setLook(LookStore.showing(id, on, in: look)) }
        case "look.size":
            if let id = msg["id"] as? String, let size = LookStore.requestedSize(msg["size"]) {
                setLook(LookStore.sizing(id, to: size, in: look))
            }
        case "look.sizes":
            setLook(Look(theme: look.theme, hidden: look.hidden))
        case "capture.drag":
            if let (file, rect) = dragRequest(msg) { shelf.beginDrag(file: file, rect: rect) }
        case "log.add":
            // The record field of the list: one line for the project Carry on shows.
            guard let kind = (msg["kind"] as? String).flatMap(EntryKind.init(rawValue:)), kind != .memo else { return }
            let text = EntryText.clean(msg["text"] as? String ?? "")
            guard !text.isEmpty else { return }
            shelf.send(logSaved: saveEntry(kind, text, project: carryOn?.currentProject?.name))
        default: _ = captures?.handle(msg)
        }
    }

    /// Log and Debrief show the project Carry on shows.
    private func syncProject() {
        let project = carryOn?.currentProject
        log?.setProject(project?.name)
        debrief?.setProject(project, records: log?.records ?? [])
    }

    /// The file and the picture's box of a `capture.drag` message, when the page named a capture it was given.
    private func dragRequest(_ msg: [String: Any]) -> (URL, CGRect)? {
        guard let id = msg["id"] as? String, let file = captures?.file(for: id),
              let x = (msg["x"] as? NSNumber)?.doubleValue, let y = (msg["y"] as? NSNumber)?.doubleValue,
              let w = (msg["w"] as? NSNumber)?.doubleValue, let h = (msg["h"] as? NSNumber)?.doubleValue,
              [x, y, w, h].allSatisfy({ $0.isFinite }) else { return nil }
        return (file, CGRect(x: x, y: y, width: w, height: h))
    }

    /// The capture list is read while something shows it: the HUD's Captures (visible, on and not folded) or the menu
    /// bar list.
    private func updateCapturesVisible() {
        let visible = monitor?.isVisible == true
        let onDesktop = visible && hud?.folded.contains("captures") == false && !look.hidden.contains("captures")
        captures?.setVisible(onDesktop || shelf.isOpen)
        // The Log is on the desktop and in the menu bar list (its record field); Debrief on the desktop only.
        log?.setVisible((visible && !look.hidden.contains("log")) || shelf.isOpen)
        debrief?.setVisible(visible && !look.hidden.contains("debrief"))
    }

    /// Codex is asked for the briefing only while it can be read: the HUD known to be seen and the Briefing on.
    private func updateBriefingVisible() {
        briefing?.setVisible(monitor?.isSeen == true && !look.hidden.contains("briefing"))
    }

    /// A new look from the page, the menu bar list or the menu: remembered, drawn, and what an off widget needs stops.
    /// The log names a widget at most, never a theme (the user's own may carry any name).
    private func setLook(_ next: Look) {
        guard next != look else { return }
        let before = look
        look = next
        if next.theme != before.theme { Log.write("look theme") }
        for (id, _) in LookStore.widgets where next.hidden.contains(id) != before.hidden.contains(id) {
            Log.write("look widget \(id) \(!next.hidden.contains(id))")
        }
        if next.sized != before.sized { Log.write("look sizes count=\(next.sized.count)") }
        do { try LookStore.save(next, to: Paths.stateFile(home: home)) } catch { Log.write("look save failed") }
        pushLook()
        fixture?.setEnabled(!next.hidden.contains("fixture"))
        updateBriefingVisible()
        updateCarryOnVisible()
        updateCapturesVisible()
    }

    private func pushLook() {
        let value = LookStore.payload(look)
        hud?.setLook(value, themes: ownThemes)
        shelf.send(look: value, themes: ownThemes)
    }

    /// themes.json may have changed (the config folder changed): read again, and drawn if it did.
    private func readOwnThemes() {
        let next = LookStore.customThemes(at: Paths.themesFile(home: home))
        guard !NSDictionary(dictionary: next).isEqual(to: ownThemes) else { return }
        ownThemes = next
        Log.write("themes reload count=\(next.count)")
        pushLook()
    }

    private func handle(_ effect: CoreEffect) {
        guard case .alert(let r) = effect else { return }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if let skip = AlertPolicy.decide(r, frontmostBundleID: front, screenLocked: screenLocked) {
            Log.write("alert skip kind=\(r.kind.rawValue) reason=\(skip.rawValue)")
            return
        }
        if let next = alertQueue.push(r) { presentAlert(next) }
    }

    private func presentAlert(_ r: AlertRequest) {
        Log.write("alert show kind=\(r.kind.rawValue)")
        if alertPanel == nil { alertPanel = AlertPanelController(webRoot: webRoot) }
        alertPanel?.show(r) { [weak self] in
            guard let self, let next = self.alertQueue.dismissCurrent() else { return }
            self.presentAlert(next)
        }
    }

    /// Sends the current phase and token totals to the page (all of `core`, as the page replaces it whole),
    /// only when they differ from what the page already has; a new or reloaded page always gets them once.
    private func pushCore() {
        let d = coreState.display()
        let fraction = ringFraction(today: tokensToday, max: config.tokenRingMax ?? tokensMax7)
        hud?.sendIfChanged("core", [
            "phase": d.phase.rawValue,
            "workingCount": d.workingCount,
            "since": d.since.map { $0.timeIntervalSince1970 } ?? NSNull(),
            "project": d.project ?? NSNull(),
            "tokensLabel": formatTokens(tokensToday),
            "ringFraction": fraction,
        ] as [String: Any])
    }

    /// Sessions that ended without a SessionEnd are dropped every 30 s; token reading runs only while visible.
    private func startCoreTimers() {
        scanner = TranscriptScanner(root: URL(fileURLWithPath: home + "/.claude/projects", isDirectory: true)) { [weak self] today, max7 in
            guard let self else { return }
            self.tokensToday = today
            self.tokensMax7 = max7
            self.pushCore()
        }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.coreState.prune(now: Date(), isAlive: { kill($0, 0) == 0 })
                self.pushCore()
            }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        pruneTimer = t
    }

    private func setScanning(_ on: Bool) {
        scanTimer?.invalidate()
        scanTimer = nil
        guard on else { return }
        scanner?.scanNow()
        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scanner?.scanNow() }
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        scanTimer = t
    }

    private func configFileChanged() {
        readOwnThemes()
        let data = try? Data(contentsOf: Paths.configFile(home: home))
        let loaded = Config.load(from: data)
        // A broken file keeps the running settings; the menu still shows the problem only at launch.
        if let problem = loaded.problem { Log.write("config problem: \(problem)"); return }
        let change = ConfigChange(from: config, to: loaded.config)
        guard !change.isEmpty else { return }
        config = loaded.config
        Log.write("config reload recreate=\(change.recreateWindow) scale=\(config.scale)")
        // The project being edited may go or stop being current, and a new scale moves the line under the field: the
        // edit ends, saved, while the carry-on panel still has the list it was opened with (setProjects comes last).
        if change.projectsChanged || change.scaleChanged { editPanel.finishSaving() }
        if change.projectsChanged { inputPanel.close() } // it shows the list it was opened with
        if change.projectsChanged { keepPanel.close() }
        if change.recreateWindow {
            closeHUD()
            shelf.reset() // it may serve a different web folder now
            alertPanel?.close() // it may serve a different web folder now
            alertPanel = nil
            alertQueue = AlertQueue()
            refreshHUD()
        } else if change.scaleChanged {
            hud?.setScale(config.scale, icons: config.desktopIcons)
        }
        if change.tokenRingMaxChanged { pushCore() }
        if change.launchAtLoginChanged { applyLaunchAtLogin() }
        if change.projectsChanged { carryOn?.setProjects(config.projects) }
        if change.fixtureFeedChanged { fixture?.setAddress(config.fixtureFeed) }
        if change.hotkeyChanged { registerHotKey() }
        if change.notionPageChanged { memo?.setPage(config.notionPage) }
        if change.captureChanged { captures?.setSettings(keepDays: config.captureKeepDays, copyOnShoot: config.captureCopy) }
    }

    /// Registers or unregisters the login item; only an app installed under ~/Applications registers.
    private func applyLaunchAtLogin() {
        let service = SMAppService.mainApp
        let installed = Bundle.main.bundleURL.path.hasPrefix(home + "/Applications/")
        if config.launchAtLogin {
            if installed { try? service.register() }
        } else {
            try? service.unregister()
        }
        let status: String
        switch service.status {
        case .enabled: status = "enabled"
        case .requiresApproval: status = "requiresApproval"
        case .notFound: status = "notFound"
        default: status = "notRegistered"
        }
        Log.write("loginItem status=\(status)")
    }

    private func closeHUD() {
        editPanel.finishSaving()
        hud?.close()
        hud = nil
        monitor?.stop()
        monitor = nil
        setScanning(false)
        carryOn?.setVisible(false)
        briefing?.setVisible(false)
        schedule?.setVisible(false)
        updateCapturesVisible()
        webWatcher?.stop()
        webWatcher = nil
    }

    @objc private func screensChanged() {
        editPanel.finishSaving() // the line may have moved
        refreshHUD()
    }

    /// An edit still open on quit is saved before the process ends (`finishSaving` writes before it returns).
    func applicationWillTerminate(_ notification: Notification) {
        editPanel.finishSaving()
    }

    private var webRoot: URL {
        if let path = config.webRoot {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return Bundle.main.resourceURL!.appendingPathComponent("web", isDirectory: true)
    }

    /// Creates, moves or closes the HUD window to match the built-in display.
    private func refreshHUD() {
        let screens: [ScreenInfo] = NSScreen.screens.compactMap(\.info)
        guard let placement = planHUD(screens: screens, prefer: DisplayChoice.get(.widgets)) else {
            if hud != nil { Log.write("no screen: closing HUD") }
            closeHUD()
            return
        }
        monitor?.displayID = placement.screenID
        if let hud {
            hud.apply(placement: placement)
        } else {
            let hud = HUDWindowController(placement: placement, webRoot: webRoot, scale: config.scale, icons: config.desktopIcons,
                                           stateFile: Paths.stateFile(home: home))
            self.hud = hud
            hud.setLook(LookStore.payload(look), themes: ownThemes)
            hud.onMessage = { [weak self] msg in
                guard let self else { return }
                switch msg["type"] as? String {
                case "core.ack":
                    self.coreState.acknowledge()
                    self.pushCore()
                case "carryon.edit":
                    self.editLine(msg)
                case "fold":
                    self.updateCarryOnVisible()
                    self.updateCapturesVisible()
                case "size":
                    // A widget sized by its corner on the desktop, or given its own size back.
                    if let id = msg["id"] as? String, let size = LookStore.requestedSize(msg["size"]) {
                        self.setLook(LookStore.sizing(id, to: size, in: self.look))
                    }
                case "widget":
                    // A widget turned off or on from the Edge Rail theme's rail.
                    if let id = msg["id"] as? String, let on = msg["on"] as? Bool {
                        self.setLook(LookStore.showing(id, on, in: self.look))
                    }
                case "capture.drag":
                    if let (file, rect) = self.dragRequest(msg) { self.hud?.beginDrag(file: file, rect: rect) }
                case "work.start":
                    self.carryOn?.startWork()
                case "memo.quick":
                    self.showInput(kind: .memo)
                case "log.edit", "memo.edit":
                    self.editEntry(msg)
                default:
                    if self.carryOn?.handle(msg) != true, self.captures?.handle(msg) != true,
                       self.log?.handle(msg) != true, self.debrief?.handle(msg) != true,
                       self.briefing?.handle(msg) != true { self.schedule?.handle(msg) }
                }
            }
            watchWebRoot()
            connectVisibility(hud: hud, displayID: placement.screenID)
        }
    }

    /// Lays the edit field over the pressed line. When it ends, the line is saved (Enter, a click elsewhere, the app
    /// ending the edit) or left as it was (Esc), and the keyboard goes back to the app the user was typing in. The text
    /// goes only to the project the field was opened for: if another project is current by then, it is dropped.
    private func editLine(_ msg: [String: Any]) {
        guard let request = EditRequest(message: msg), let hud, let carryOn, let project = carryOn.currentProject,
              !editPanel.isOpen else { return }
        carryOn.setEditing(true)
        editPanel.open(frame: request.screenFrame(panelFrame: hud.panel.frame), fontSize: CGFloat(request.fontPx),
                       text: carryOn.currentMemoText) { [weak self] text in
            guard let self else { return }
            if let text, let carryOn = self.carryOn, carryOn.currentProject == project {
                Log.write("carryon edit commit")
                carryOn.commitMemo(text) // while editing is still on, so the page never shows the old line again
            } else {
                Log.write("carryon edit cancel")
            }
            self.carryOn?.setEditing(false)
            self.hud?.releaseKeyIfHeld() // a closing edit panel hands the keyboard back to the HUD panel if it had it
        }
        Log.write("carryon edit open")
    }

    /// Only a folder set by `webRoot` is watched; the bundled files never change.
    private func watchWebRoot() {
        guard config.webRoot != nil else { return }
        webWatcher = FileWatcher(paths: [webRoot], latency: 0.2) { [weak self] in self?.hud?.reload() }
    }

    private func connectVisibility(hud: HUDWindowController, displayID: UInt32) {
        let monitor = VisibilityMonitor(displayID: displayID)
        self.monitor = monitor
        monitor.onChange = { [weak hud, weak self] visible in
            guard let hud else { return }
            hud.call("window.hud && window.hud.setVisible(\(visible))")
            hud.mouseTracker.isEnabled = visible
            self?.setScanning(visible)
            self?.updateCarryOnVisible()
            // Before the schedule: it may draw at once, and Codex is asked then. Only a HUD known to be seen counts.
            self?.updateBriefingVisible()
            self?.schedule?.setVisible(visible)
            self?.updateCapturesVisible()
            if visible { self?.fixture?.shown() }
        }
        // The page has said what it paints and no window covers it: from now on the HUD is known to be seen. The
        // schedule draws again so that the briefing hears today's entries with that.
        monitor.onMeasured = { [weak self] in
            self?.updateBriefingVisible()
            self?.schedule?.seenChanged()
        }
        monitor.onWake = { [weak hud] in hud?.call("window.hud && window.hud.boot()") }
        hud.onPaint = { [weak monitor] rects in monitor?.paintRects = rects }
        hud.onReady = { [weak self, weak hud, weak monitor] in
            guard let self, let hud, let monitor else { return }
            // A reloaded page starts visible; tell it if it should not be.
            if !monitor.isVisible { hud.call("window.hud && window.hud.setVisible(false)") }
            self.pushCore() // a new page starts without the session state
            self.carryOn?.pageReady()
            self.schedule?.pageReady()
            self.fixture?.pageReady()
            self.captures?.pageReady()
            self.log?.pageReady()
            self.debrief?.pageReady()
            // Every new or reloaded page: after a crash it runs in a new web process, and measure-cpu.sh reads the last line.
            Log.write("start pid=\(ProcessInfo.processInfo.processIdentifier) web=\(hud.webProcessID)")
        }
        monitor.start()
        setScanning(monitor.isVisible)
        updateCarryOnVisible()
        updateBriefingVisible() // not yet seen: a new monitor only assumes the HUD is visible
        schedule?.setVisible(monitor.isVisible)
        updateCapturesVisible()
    }

    /// Git is read only while the carry-on panel can be seen: the HUD visible and the panel not folded (spec 4.9).
    /// Folded, it still shows and switches its project; unfolding reads at once.
    private func updateCarryOnVisible() {
        carryOn?.setVisible(monitor?.isVisible == true && hud?.folded.contains("carryon") == false && !look.hidden.contains("carryon"))
    }

    @objc private func reloadHUD() { hud?.reload() }
    @objc private func resetMoves() { hud?.resetMoves() }

    private func installStatusItem(problem: String?) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.ringImage()
        let menu = NSMenu()
        if let problem {
            let note = NSMenuItem(title: problem, action: nil, keyEquivalent: "")
            note.isEnabled = false
            menu.addItem(note)
            menu.addItem(.separator())
        }
        let reload = NSMenuItem(title: "HUD 다시 불러오기", action: #selector(reloadHUD), keyEquivalent: "")
        reload.target = self
        menu.addItem(reload)
        let places = NSMenuItem(title: "위젯을 처음 자리로", action: #selector(resetMoves), keyEquivalent: "")
        places.target = self
        menu.addItem(places)
        // The theme and the widgets, also here: this menu works when the list's page cannot be shown.
        let themes = NSMenu()
        themes.delegate = self
        themeMenu = themes
        let themeItem = NSMenuItem(title: "테마", action: nil, keyEquivalent: "")
        themeItem.submenu = themes
        menu.addItem(themeItem)
        let widgets = NSMenu()
        widgets.delegate = self
        widgets.autoenablesItems = false // the size row is dimmed when no widget has a size of its own
        widgetMenu = widgets
        let widgetItem = NSMenuItem(title: "위젯", action: nil, keyEquivalent: "")
        widgetItem.submenu = widgets
        menu.addItem(widgetItem)
        let open = NSMenuItem(title: "설정 폴더 열기", action: #selector(openConfigFolder), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let quit = NSMenuItem(title: "종료", action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        // A click brings down the menu bar list (captures and the same three rows); a right click or an ⌥ click
        // shows this plain menu.
        statusMenu = menu
        item.button?.target = self
        item.button?.action = #selector(statusItemPressed)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    @objc private func statusItemPressed() {
        let event = NSApp.currentEvent
        let modifiers = event?.modifierFlags ?? []
        // A control-click is the Mac's right click.
        if event?.type == .rightMouseUp || modifiers.contains(.option) || modifiers.contains(.control) {
            shelf.close()
            statusItem?.menu = statusMenu
            statusItem?.button?.performClick(nil) // shows the menu and returns when it is dismissed
            statusItem?.menu = nil
        } else {
            guard !screenLocked else { return }
            shelf.toggle(under: statusItem?.button, webRoot: webRoot)
        }
    }

    /// The two submenus are drawn as they open, with a mark on the theme in use and on the widgets that are on.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if menu === themeMenu {
            for name in LookStore.themeNames(custom: ownThemes) {
                let item = NSMenuItem(title: name, action: #selector(chooseTheme(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = name
                item.state = name == look.theme ? .on : .off
                menu.addItem(item)
            }
        } else if menu === widgetMenu {
            for (id, label) in LookStore.widgets {
                let item = NSMenuItem(title: label, action: #selector(toggleWidget(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = id
                item.state = look.hidden.contains(id) ? .off : .on
                menu.addItem(item)
            }
            menu.addItem(.separator())
            // which screen the widgets are on; a monitor only when one is there
            let now = DisplayChoice.get(.widgets) ?? .builtin
            for (kind, title) in [(DisplayKind.builtin, "맥북 화면에 두기"), (.external, "외부 모니터에 두기")] {
                let item = NSMenuItem(title: title, action: #selector(chooseWidgetScreen(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = kind.rawValue
                item.state = kind == now ? .on : .off
                item.isEnabled = NSScreen.of(kind) != nil
                menu.addItem(item)
            }
            menu.addItem(.separator())
            let sizes = NSMenuItem(title: "위젯 크기를 처음으로", action: #selector(resetSizes), keyEquivalent: "")
            sizes.target = self
            sizes.isEnabled = !look.sized.isEmpty
            menu.addItem(sizes)
        }
    }

    @objc private func chooseTheme(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        setLook(LookStore.choosing(name, in: look))
    }

    @objc private func toggleWidget(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        setLook(LookStore.showing(id, look.hidden.contains(id), in: look))
    }

    @objc private func chooseWidgetScreen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let kind = DisplayKind(rawValue: raw), NSScreen.of(kind) != nil else { return }
        DisplayChoice.set(.widgets, kind)
        Log.write("display part=widgets kind=\(kind.rawValue) menu=1")
        refreshHUD()
    }

    @objc private func resetSizes() { setLook(Look(theme: look.theme, hidden: look.hidden)) }

    @objc private func openConfigFolder() {
        let dir = Paths.configDir(home: home)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// Broken ring with a centre dot, drawn in code; 18pt template image.
    private static func ringImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.set()
            let c = NSPoint(x: rect.midX, y: rect.midY)
            let ring = NSBezierPath()
            ring.appendArc(withCenter: c, radius: 6.5, startAngle: 30, endAngle: 330)
            ring.lineWidth = 1.6
            ring.lineCapStyle = .round
            ring.stroke()
            NSBezierPath(ovalIn: NSRect(x: c.x - 1.8, y: c.y - 1.8, width: 3.6, height: 3.6)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
