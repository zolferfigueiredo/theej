#if canImport(AppKit)
    import AppKit
    import ServiceManagement

    // A text field takes ⌘A, ⌘C, ⌘V and ⌘X from the Edit menu, and TheeJ has no menus in the menu bar, so
    // its windows match those keys themselves. By the typed letter, or on a layout that types no Latin
    // letter, by the key where A, C, V and X sit, as the menus do.
    final class EditingWindow: NSWindow {
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let byLetter: [String: Selector] = [
                "a": #selector(NSText.selectAll(_:)), "c": #selector(NSText.copy(_:)),
                "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)),
            ]
            let byKey: [UInt16: String] = [0: "a", 8: "c", 9: "v", 7: "x"]
            let typed = event.charactersIgnoringModifiers?.lowercased() ?? ""
            let letter = typed.allSatisfy(\.isASCII) ? typed : byKey[event.keyCode] ?? ""
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, let action = byLetter[letter],
                NSApp.sendAction(action, to: nil, from: self)
            {
                return true
            }
            return super.performKeyEquivalent(with: event)
        }
    }

    // macOS 27 hides menu item images unless an item asks to show its own (preferredImageVisibility = .visible, 1).
    // Set by key, as the macOS 26 SDK has no such property.
    func showImages(_ menu: NSMenu) {
        guard #available(macOS 27, *) else { return }
        for item in menu.items {
            if item.image != nil { item.setValue(1, forKey: "preferredImageVisibility") }
            if let submenu = item.submenu { showImages(submenu) }
        }
    }

    // The menu bar while Settings is open, as Deploydz's.
    func mainMenu(_ target: MenuBar?) -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let menu = NSMenu(title: title)
            menu.items = items
            bar.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            return menu
        }
        // Goes to whatever has the focus.
        func item(_ key: String, _ action: Selector, _ shortcut: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: tr(key), action: action, keyEquivalent: shortcut)
            item.keyEquivalentModifierMask = modifiers
            return item
        }
        func own(_ key: String, _ action: Selector, _ shortcut: String = "") -> NSMenuItem {
            let item = item(key, action, shortcut)
            item.target = target
            return item
        }
        _ = add(
            appName,
            [
                own("about", #selector(MenuBar.about)), own("check", #selector(MenuBar.checkNow)), .separator(),
                own("settings", #selector(MenuBar.openSettings), ","), .separator(),
                item("hide_app", #selector(NSApplication.hide), "h"), item("hide_others", #selector(NSApplication.hideOtherApplications), "h", [.command, .option]),
                item("show_all", #selector(NSApplication.unhideAllApplications)), .separator(),
                // Cmd-Q only closes the window: quitting would stop every board.
                item("close_window", #selector(NSWindow.performClose), "q"), own("quit", #selector(MenuBar.quit)),
            ])
        _ = add(tr("file"), [item("close_window", #selector(NSWindow.performClose), "w")])
        _ = add(
            tr("edit"),
            [
                item("undo", Selector(("undo:")), "z"), item("redo", Selector(("redo:")), "z", [.command, .shift]), .separator(),
                item("cut", #selector(NSText.cut), "x"), item("copy", #selector(NSText.copy(_:)), "c"), item("paste", #selector(NSText.paste), "v"),
                item("select_all", #selector(NSText.selectAll), "a"),
            ])
        NSApplication.shared.windowsMenu = add(
            tr("window"),
            [
                item("minimize", #selector(NSWindow.performMiniaturize), "m"), item("zoom", #selector(NSWindow.performZoom)), .separator(),
                item("bring_all_to_front", #selector(NSApplication.arrangeInFront)),
            ])
        NSApplication.shared.helpMenu = add(tr("help"), [own("app_help", #selector(MenuBar.showHelp))])
        return bar
    }

    final class MenuBar: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, NSTextFieldDelegate {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()  // a right click's, lent to the item only while it opens
        // An update check or install is running. About's Check for updates… goes off with it, and stays off
        // while an installed update waits for Reopen.
        var checking = false {
            didSet { checkButton?.isEnabled = !checking && UpdateProgress.underway == nil }
        }
        weak var checkButton: NSButton?
        var settingsWindow: NSWindow?
        var tabs: [NSToolbarItem.Identifier: NSView] = [:]  // Settings' pages, kept while another is shown
        var draft = Setup() {
            didSet { dimApply() }
        }
        var applyButtons: [NSButton] = []
        let boardRows = NSStackView()
        let showName = NSSwitch()
        let showIcon = NSSwitch()  // on while the icon shows: setup.hideIcon the other way round
        let launchAtLogin = NSSwitch()
        let showNameLabel = NSTextField(labelWithString: "")  // these three are dimmed with the icon hidden
        let showProfiles = NSSwitch()
        let profileListLabel = NSTextField(labelWithString: "")
        let iconPicker = NSPopUpButton()
        let iconLabel = NSTextField(labelWithString: "")
        let languagePicker = NSPopUpButton()
        let m1ddcStatus = NSTextField(labelWithString: "")
        let m1ddcButton = NSButton(title: "", target: nil, action: nil)
        var m1ddcSupport = NSStackView()
        var m1ddcInstallStarted = false  // the button checks again instead of installing
        var m1ddcBroken = false  // installed, but it fails
        let boardsPage = NSStackView()  // the Boards tab, built again on each change
        var shownBoard: String?  // the board the Boards tab shows
        var picked: [String: Int] = [:]  // each board's picked control in Draw
        var arranging: Set<String> = []  // the boards whose Draw shows the arrows that move a control
        var importNote: (board: String, text: String)?  // what the last Import left out, or why it or Export failed
        var boardSetup: (total: Int, done: Int)?  // while the boards counted on General are added one by one
        weak var drawing: BoardDrawing?
        weak var inspectorClear: NSButton?
        var scrollers: [String: NSScrollView] = [:]  // the Boards tab's lists that scroll, kept where they were as it is built again
        var listRows: [Int: NSView] = [:]  // List's rows by control, which light up as they move
        var listArrows: [Int: NSButton] = [:]  // what opens each row's list of what its control can do
        var picksPopover: NSPopover?  // that list, while it is open
        weak var pickRows: NSStackView?  // the rows of the list shown, in Draw or in the popover
        weak var pickField: NSSearchField?
        var pickSearch = (of: "", query: "")  // what is typed in it, and the control it was typed for
        var jobMenu: (jobs: [Target], apps: Bool) = ([], false)  // the shown board's job choices, as last built
        var recorder: Any?  // the key monitor while a shortcut is being recorded
        weak var recordingField: ShortcutField?
        var boardsFooter: NSStackView?  // the Boards tab's Close and Apply, kept as the tab is built again
        var liveValues: [String: [Int]] = [:]  // each board's values as last drawn
        var recordNext: Int?  // a button whose new Press a shortcut starts recording once its row is built
        var dialog: Dialog?  // the open sheet, kept alive while it is open
        var sheet: NSWindow?
        var calibrationWindow: NSWindow?
        var wizard: (board: String, run: CalWizard)?
        var calibrationOffered: Set<String> = []
        let stepTitle = NSTextField(labelWithString: "")
        let stepBody = NSTextField(wrappingLabelWithString: "")
        let stepCount = NSTextField(labelWithString: "")
        let stepWarning = NSTextField(wrappingLabelWithString: "")
        let stepNote = NSTextField(wrappingLabelWithString: "")
        let redoButton = NSButton(title: "", target: nil, action: nil)
        let skipAllButton = NSButton(title: "", target: nil, action: nil)
        let skipButton = NSButton(title: "", target: nil, action: nil)
        let nextButton = NSButton(title: "", target: nil, action: nil)
        let cancelButton = NSButton(title: "", target: nil, action: #selector(NSWindow.performClose(_:)))

        override init() {
            super.init()
            prefs.register(defaults: ["updateEvery": 604800, "showDataInMenu": true])
            menu.delegate = self
            menu.autoenablesItems = false
            menuNeedsUpdate(menu)
            item.button?.target = self
            item.button?.action = #selector(clickIcon)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            item.button?.imagePosition = .imageLeading
            refresh()

            let updates = Timer(timeInterval: 3600, target: self, selector: #selector(autoCheck), userInfo: nil, repeats: true)
            updates.tolerance = 600
            RunLoop.main.add(updates, forMode: .common)
            autoCheck()
        }

        // A click opens Settings, and a right or Control-click the menu.
        @objc func clickIcon() {
            guard let event = NSApp.currentEvent, event.type == .rightMouseUp || event.modifierFlags.contains(.control) else {
                return openSettings()
            }
            item.menu = menu
            item.button?.performClick(nil)  // returns once the menu closes
            item.menu = nil
        }

        func entry(_ title: String, _ action: Selector, _ key: String, symbol: String? = nil) -> NSMenuItem {
            let mi = NSMenuItem(title: title, action: action, keyEquivalent: key)
            mi.target = self
            mi.isEnabled = true
            mi.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            return mi
        }

        func statusText(_ board: Board) -> String {
            let status = shared.status(board.id)
            if status.connected { return tr("connected", ["port": status.port ?? "?"]) }
            if status.busy { return tr("port_busy", ["port": status.port ?? "?"]) }
            return tr("not_connected")
        }

        // Rebuilt as the menu opens, so the status lines are never stale. Settings first, then a block for each
        // board that is on: its status, its jobs' levels, its profiles and its Calibrate.
        func menuNeedsUpdate(_ menu: NSMenu) {
            let setup = shared.config().setup
            menu.removeAllItems()
            func label(_ text: String) -> NSMenuItem {
                let mi = NSMenuItem(title: text, action: nil, keyEquivalent: "")
                mi.isEnabled = false
                return mi
            }
            menu.addItem(entry(tr("settings"), #selector(openSettings), ","))
            menu.addItem(.separator())
            let showData = prefs.bool(forKey: "showDataInMenu")
            let boards = setup.boards.filter(\.enabled)
            // Only a connected board has levels to show.
            if boards.contains(where: { shared.status($0.id).connected }) {
                let data = entry(tr("show_data"), #selector(toggleData), "")
                data.state = showData ? .on : .off
                menu.addItem(data)
                menu.addItem(.separator())
            }
            if boards.isEmpty {
                menu.addItem(label(tr("boards.none")))
                menu.addItem(.separator())
            }
            for board in boards {
                let connected = shared.status(board.id).connected
                menu.addItem(.sectionHeader(title: tr("menu.board", ["name": clipped(board.name, to: 30), "status": statusText(board)])))
                if showData, connected {
                    let lines = shared.lines(board.id)
                    // An app's line has its icon. Once one does, the others get a blank, to keep their text in line.
                    let icons = lines.map { menuIcon($0.target) }
                    let blank = icons.contains { $0 != nil } ? NSImage(size: NSSize(width: 16, height: 16)) : nil
                    for (line, icon) in zip(lines, icons) {
                        let item = label(line.text)
                        item.image = icon ?? blank
                        menu.addItem(item)
                    }
                }
                if setup.showProfiles {
                    for (index, profile) in board.profiles.enumerated() {
                        let mi = entry(clipped(profile.name, to: 30), #selector(pickProfile), profile.shortcut?.key ?? "")
                        mi.keyEquivalentModifierMask = profile.shortcut?.flags ?? []
                        mi.tag = index
                        mi.representedObject = board.id
                        mi.state = index == board.active ? .on : .off
                        menu.addItem(mi)
                    }
                }
                menu.addItem(.separator())
            }
            // Registering from anywhere else (a build folder) would point the login item at a bundle that disappears.
            let login = entry(tr("login"), #selector(toggleLogin), "")
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
            login.isEnabled = Bundle.main.bundlePath.hasPrefix("/Applications/")
            menu.addItem(login)
            let dock = entry(tr("dock"), #selector(toggleDock), "")
            dock.state = inDock() ? .on : .off
            menu.addItem(dock)
            menu.addItem(.separator())
            menu.addItem(entry(tr("about"), #selector(about), "", symbol: "info.circle"))
            menu.addItem(.separator())
            // While an update installs, and until Reopen, its step stands in, in plain text that greys out:
            // the bold "Update available!" still looked clickable.
            let check = entry(UpdateProgress.underway ?? tr("check"), #selector(checkNow), "", symbol: "arrow.down.circle")
            check.isEnabled = !checking && UpdateProgress.underway == nil
            if let version = availableUpdate(), UpdateProgress.underway == nil {
                check.attributedTitle = updateAvailableTitle(version)
                check.image = updateAvailableIcon()
            }
            menu.addItem(check)
            let every = NSMenu()
            for (seconds, title) in [(86400, tr("daily")), (604800, tr("weekly")), (0, tr("never"))] {
                let choice = entry(title, #selector(pickUpdateEvery), "")
                choice.tag = seconds
                choice.state = prefs.integer(forKey: "updateEvery") == seconds ? .on : .off
                every.addItem(choice)
            }
            let auto = NSMenuItem(title: tr("auto"), action: nil, keyEquivalent: "")
            auto.submenu = every
            auto.image = NSImage(size: NSSize(width: 16, height: 16))  // lines the title up with the icon rows
            menu.addItem(auto)
            menu.addItem(.separator())
            menu.addItem(entry(tr("quit"), #selector(quit), "q", symbol: "xmark.square"))
            showImages(menu)
        }

        // No levels here: nothing calls this as they change, so they would be stale. The icon is parked while no
        // board is connected, and the name beside it is each connected board's profile.
        func refresh() {
            let setup = shared.config().setup
            let connected = setup.boards.filter { $0.enabled && shared.status($0.id).connected }
            item.isVisible = !setup.hideIcon
            item.button?.image = menuBarIcon(setup.icon, parked: connected.isEmpty)
            // In labelColor, not a plain title's controlTextColor, which is dimmed like a template on the menu bars
            // of the displays not in use: see menuBarIcon.
            let names = connected.map { clipped($0.profile.name, to: 20) }.joined(separator: " · ")
            item.button?.attributedTitle = NSAttributedString(
                string: setup.showName ? names : "",
                attributes: [.foregroundColor: NSColor.labelColor])
            item.button?.toolTip =
                "\(appName): "
                + (connected.isEmpty
                    ? tr("not_connected")
                    : connected.map { "\($0.name) · \($0.profile.name)" }.joined(separator: ", "))
        }

        // A board connected or went away.
        func statusChanged(_ id: String) {
            refresh()
            if settingsWindow?.isVisible == true { reloadDraft() }
            if wizard?.board == id { showStep() }
        }

        func makeWindow(_ title: String, _ content: NSView) -> NSWindow {
            let window = EditingWindow(
                contentRect: .zero, styleMask: [.titled, .closable],
                backing: .buffered, defer: false)
            window.title = title
            window.contentView = content
            window.isReleasedWhenClosed = false
            fit(window)
            window.center()
            return window
        }

        // Keeps the top edge where it is: setContentSize keeps the bottom one, so the title bar would move.
        func fit(_ window: NSWindow, animate: Bool = false) {
            guard let size = window.contentView?.fittingSize else { return }
            var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
            frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
            window.setFrame(frame, display: true, animate: animate)
        }

        // A menu bar app is never frontmost on its own, and activation can be refused once the user has
        // moved to another app (as by the end of a calibration), hence ordering front regardless.
        func present(_ window: NSWindow) {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }

        @objc func about() {
            openSettings()
            showTab(.about)
        }

        // Only the name is a link. The tooltip holds the URL, so hovering also shows where it goes.
        func link(_ name: String, _ url: String) -> NSButton {
            let link = NSButton(title: name, target: self, action: #selector(openLink))
            link.isBordered = false
            link.contentTintColor = .linkColor
            link.toolTip = url
            return link
        }

        func credit(_ prefix: String, _ name: String, _ url: String) -> NSStackView {
            let line = NSStackView(views: [NSTextField(labelWithString: prefix), link(name, url)])
            line.spacing = 3
            line.alignment = .firstBaseline
            return line
        }

        @objc func openLink(_ sender: NSButton) {
            if let url = sender.toolTip.flatMap(URL.init(string:)) { NSWorkspace.shared.open(url) }
        }

        @objc func pickProfile(_ sender: NSMenuItem) {
            guard let id = sender.representedObject as? String else { return }
            setProfiles([HotKeyTarget(board: id, profile: sender.tag)])
        }

        // Shortcuts, the menu and the boards' buttons switch profiles here, which saves once. A board gets its
        // mutes back first, and its knobs start again from where their new jobs are.
        func setProfiles(_ targets: [HotKeyTarget]) {
            var setup = shared.config().setup
            var switched: [Board] = []
            for target in targets {
                guard let index = setup.index(of: target.board) else { continue }
                let board = setup.boards[index]
                let next = target.step != 0 ? board.stepped(target.step) : target.profile
                guard board.profiles.indices.contains(next) else { continue }
                engineQueue.async {
                    unmuteAll(board)
                    boardStates[board.id]?.mixer.forgetKnobs()
                }
                setup.boards[index].active = next
                switched.append(setup.boards[index])
                // Apply makes the profile Settings shows active, so it has to follow or Apply would switch back.
                if settingsWindow?.isVisible == true, let shown = draft.index(of: board.id),
                    draft.boards[shown].profiles.indices.contains(next)
                {
                    draft.boards[shown].active = next
                }
            }
            guard let first = switched.first else { return }
            shared.setSetup(setup)
            keepAppVolumes(for: setup)
            refresh()
            let name = setup.boards.count > 1 ? "\(first.name) · \(first.profile.name)" : first.profile.name
            showHUD(hudProfile, on: pointerDisplayID(), 0, text: name, place: (first.active, first.profiles.count))
            if settingsWindow?.isVisible == true { reloadDraft() }
        }

        func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
            openSettings()
            return false
        }

        func applicationDidChangeScreenParameters(_ notification: Notification) { placeShades() }

        // Only TheeJ's own zoom, so quitting leaves one from Accessibility Zoom alone. A mixer's lights go off.
        func applicationWillTerminate(_ notification: Notification) {
            if zoomTracker != nil { setZoom(0) }
            engineQueue.sync {
                for state in boardStates.values { state.lights?.off() }
            }
        }

        // A light action: the pattern of the SMC-Mixer the button is on, or of every SMC-Mixer when it is on
        // another board. Saved at once, as a board's own settings are, and named in the HUD as a profile is.
        func changeLights(_ id: String, _ change: (String) -> String) {
            var setup = shared.config().setup
            let own = setup.board(id)?.type == .smc
            var changed: [Board] = []
            for index in setup.boards.indices where setup.boards[index].type == .smc && (!own || setup.boards[index].id == id) {
                let pattern = parseLightPattern(change(setup.boards[index].lights))
                setup.boards[index].lights = pattern
                changed.append(setup.boards[index])
                if let shown = draft.index(of: setup.boards[index].id) { draft.boards[shown].lights = pattern }
            }
            guard let first = changed.first else { return }
            shared.setSetup(setup)
            applyLights(setup)
            let style = tr("lights.\(first.lights.isEmpty ? "off" : first.lights)")
            let mixers = setup.boards.filter { $0.type == .smc }.count
            showHUD(
                first.lights.isEmpty ? "lightbulb.slash" : "lightbulb.fill", on: pointerDisplayID(), 0,
                text: mixers > 1 && changed.count == 1 ? "\(first.name) · \(style)" : style)
        }

        @objc func showHelp() { NSWorkspace.shared.open(URL(string: "https://theej.zolfer.com/")!) }

        @objc func quit() {
            NSApp.terminate(nil)
        }

        @objc func toggleLogin() {
            let service = SMAppService.mainApp
            do {
                if service.status == .enabled { try service.unregister() } else { try service.register() }
            } catch {
                print("launch at login: \(error.localizedDescription)")
            }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }

        // The restart blinks the screen and the menu bar, so it's asked first. Cancel changes nothing.
        @objc func toggleDock() {
            guard alert(tr("dock_restart_title"), tr("dock_restart_text"), tr("dock_restart"), tr("cancel")) else { return }
            toggleDockTile()
        }

        @objc func toggleData() {
            prefs.set(!prefs.bool(forKey: "showDataInMenu"), forKey: "showDataInMenu")
        }

        @objc func pickUpdateEvery(_ sender: NSMenuItem) {
            prefs.set(sender.tag, forKey: "updateEvery")
        }

        // From the popup in Settings.
        @objc func pickLanguage(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            // Once the click is over: Settings is built again, and the popup that sent this with it.
            DispatchQueue.main.async { [self] in setLanguage(Language.allCases[index]) }
        }

        // The menu is rebuilt as it opens and the calibration window at each step. Settings is built once,
        // so it is built again, on the same tab, in the same place and with its unsaved edits.
        func setLanguage(_ language: Language) {
            prefs.set(language.rawValue, forKey: "language")
            refresh()
            NSApp.mainMenu = mainMenu(self)
            if wizard != nil { showStep() }
            guard let old = settingsWindow else { return }
            let tab = old.toolbar?.selectedItemIdentifier ?? .general
            let corner = NSPoint(x: old.frame.minX, y: old.frame.maxY)
            let visible = old.isVisible
            stopRecording()
            closeSheet()
            settingsWindow = nil
            old.orderOut(nil)  // not close(), which would take the app out of the Dock and ⌘Tab for a moment
            guard visible else { return }
            showSettings()
            showTab(tab)
            settingsWindow?.setFrameTopLeftPoint(corner)
        }
    }
#endif
