#if canImport(AppKit)
    import AppKit
    import ServiceManagement

    // TheeJ's windows match the Edit menu's ⌘A, ⌘C, ⌘V, ⌘X and ⌘Z before the menu does. By the typed letter, or on a layout that types no Latin letter, by the key where they sit, as the menus do.
    // step is what ⌘Z and ⇧⌘Z do while no text is being edited.
    func editingKey(_ event: NSEvent, step: ((_ forth: Bool) -> Void)? = nil) -> Bool {
        let byLetter: [String: Selector] = [
            "a": #selector(NSText.selectAll(_:)), "c": #selector(NSText.copy(_:)),
            "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)),
        ]
        let byKey: [UInt16: String] = [0: "a", 8: "c", 9: "v", 7: "x", 6: "z"]
        let typed = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let letter = typed.allSatisfy(\.isASCII) ? typed : byKey[event.keyCode] ?? ""
        let keys = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if letter == "z", keys == .command || keys == [.command, .shift] {
            let forth = keys != .command
            if NSApp.keyWindow?.firstResponder is NSText { return NSApp.sendAction(Selector((forth ? "redo:" : "undo:")), to: nil, from: nil) }
            step?(forth)
            return step != nil
        }
        guard keys == .command, let action = byLetter[letter] else { return false }
        return NSApp.sendAction(action, to: nil, from: nil)
    }

    final class EditingWindow: NSWindow {
        var step: ((_ forth: Bool) -> Void)?
        override func performKeyEquivalent(with event: NSEvent) -> Bool { editingKey(event, step: step) || super.performKeyEquivalent(with: event) }

        // After every event, and Desk after every resize: macOS puts the close, minimize and zoom buttons back when it lays the title
        // bar out, and makes new ones as the window opens and after full screen.
        override func update() {
            super.update()
            placeButtons()
        }

        // A new title lays the title bar out too, but only later, and the buttons would stay there until the next event.
        override var title: String {
            didSet {
                guard title != oldValue else { return }
                layoutIfNeeded()
                placeButtons()
            }
        }

        // Halfway down the head, and centered over the thin sidebar's profiles, at both of its widths. In full screen they are the
        // system's.
        func placeButtons() {
            guard !styleMask.contains(.fullScreen) else { return }
            for (i, kind) in [ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
                guard let button = standardWindowButton(kind), let bar = button.superview else { continue }
                let size = button.frame.size
                let middle = (Side.gap + Side.thin) / 2 + 20 * CGFloat(i - 1)
                let place = NSPoint(x: middle - size.width / 2, y: bar.bounds.height - (Head.height + size.height) / 2)
                if button.frame.origin != place { button.setFrameOrigin(place) }
            }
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

    // The menu bar while the window is open, as Deploydz's.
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
        func own(_ key: String, _ action: Selector, _ shortcut: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = item(key, action, shortcut, modifiers)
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
                own("undo", #selector(MenuBar.undo), "z"), own("redo", #selector(MenuBar.redo), "z", [.command, .shift]), .separator(),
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

    final class MenuBar: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()  // a right click's, lent to the item only while it opens
        // An update check or install is running. About's Check for updates… goes off with it, and stays off
        // while an installed update waits for Reopen.
        var checking = false { didSet { desk?.needsRefresh() } }
        var desk: Desk?  // the window, while it is open
        private var calibrationOffered: Set<String> = []

        override init() {
            super.init()
            prefs.register(defaults: ["updateEvery": isBeta(appVersion) ? 86400 : 604800, "showDataInMenu": true])
            menu.delegate = self
            menu.autoenablesItems = false
            menuNeedsUpdate(menu)
            item.button?.target = self
            item.button?.action = #selector(clickIcon)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            item.button?.imagePosition = .imageLeading
            refresh()

            let updates = Timer(timeInterval: 600, target: self, selector: #selector(autoCheck), userInfo: nil, repeats: true)
            updates.tolerance = 60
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
            let hourly = offersHourly(appVersion, prefs) ? [(3600, tr("hourly"))] : []
            for (seconds, title) in hourly + [(86400, tr("daily")), (604800, tr("weekly")), (0, tr("never"))] {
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
            desk?.needsRefresh()
        }

        @objc func openSettings() { show(nil) }
        @objc func about() { show(.about) }

        private func show(_ page: Page?) {
            desk = desk ?? Desk()
            desk?.open(page)
        }

        // Once per launch per board, as it connects with a control not found yet: after Add, or a board from before boards that
        // was never calibrated. What the user is in the middle of comes first.
        func calibrateIfNeeded(_ id: String) {
            guard let board = shared.config().setup.board(id), board.type != .smc, !board.calibrated, desk?.run == nil, desk?.busy != true,
                calibrationOffered.insert(id).inserted
            else { return }
            openSettings()
            desk?.show(board: id)
            desk?.calibrate(board.controls.indices.filter { board.controls[$0].input == nil })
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
            }
            guard let first = switched.first else { return }
            shared.setSetup(setup)
            keepAppVolumes(for: setup)
            refresh()
            let name = setup.boards.count > 1 ? "\(first.name) · \(first.profile.name)" : first.profile.name
            showHUD(hudProfile, on: pointerDisplayID(), 0, text: name, place: (first.active, first.profiles.count))
            desk?.needsRefresh()
        }

        func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
            openSettings()
            return false
        }

        func applicationDidChangeScreenParameters(_ notification: Notification) {
            placeShades()
            desk?.look()
        }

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
            }
            guard let first = changed.first else { return }
            shared.setSetup(setup)
            applyLights(setup)
            desk?.needsRefresh()
            let style = tr("lights.\(first.lights.isEmpty ? "off" : first.lights)")
            let mixers = setup.boards.filter { $0.type == .smc }.count
            showHUD(
                first.lights.isEmpty ? "lightbulb.slash" : "lightbulb.fill", on: pointerDisplayID(), 0,
                text: mixers > 1 && changed.count == 1 ? "\(first.name) · \(style)" : style)
        }

        // The Edit menu's: of the text being edited, else of the window, as its own buttons.
        @objc func undo() { step(forth: false) }
        @objc func redo() { step(forth: true) }

        private var typing: Bool { NSApp.keyWindow?.firstResponder is NSText }
        private var steps: Desk? { desk?.window.isKeyWindow == true ? desk : nil }  // not under a sheet

        private func step(forth: Bool) {
            if typing { NSApp.sendAction(Selector((forth ? "redo:" : "undo:")), to: nil, from: nil) } else if forth { steps?.redo() } else { steps?.undo() }
        }

        // Only the main menu asks: the icon's own dims its items itself.
        func validateMenuItem(_ item: NSMenuItem) -> Bool {
            switch item.action {
            case #selector(undo): typing || steps?.done.isEmpty == false
            case #selector(redo): typing || steps?.undone.isEmpty == false
            case #selector(checkNow): !checking && UpdateProgress.underway == nil
            default: true
            }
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
            setUpdateEvery(sender.tag, in: prefs)
        }
    }
#endif
