#if canImport(AppKit)
    import AppKit
    import Carbon.HIToolbox
    import UniformTypeIdentifiers

    typealias Step = (before: Setup, after: Setup)

    // A shortcut being recorded. id says which: "next", "previous", "profile" or "keys", a button's own.
    final class Recording {
        let id: String
        let clashes: ((Shortcut) -> Bool)?  // nil for keys a button presses, which any app may have too
        let done: (Shortcut?) -> Void
        var refused: String?
        var monitor: Any?

        init(_ id: String, clashes: ((Shortcut) -> Bool)?, done: @escaping (Shortcut?) -> Void) { (self.id, self.clashes, self.done) = (id, clashes, done) }
    }

    // Every change lands at once and is a step to go back from.
    extension Desk {
        func change(_ edit: (inout Setup) -> Void) {
            let before = setup
            var after = before
            edit(&after)
            for b in after.boards.indices {
                if after.boards[b].name.trimmingCharacters(in: .whitespaces).isEmpty { after.boards[b].name = tr("device.type.\(after.boards[b].type.rawValue)") }
                for p in after.boards[b].profiles.indices where after.boards[b].profiles[p].name.trimmingCharacters(in: .whitespaces).isEmpty {
                    after.boards[b].profiles[p].name = tr("profile_n", ["n": p + 1])
                }
            }
            guard after != before else { return needsRefresh() }
            done.append((before, after))
            if done.count > 50 { done.removeFirst() }
            undone = []
            save(after, from: before)
            askForWhatIsNew(after, since: before)
        }

        // The board shown.
        func edit(_ edit: (inout Board) -> Void) {
            change { setup in if let index = shown.flatMap(setup.index) { edit(&setup.boards[index]) } }
        }

        func undo() {
            leave()
            guard let step = done.popLast() else { return }
            undone.append(step)
            take(step.before, from: step.after)
        }

        func redo() {
            leave()
            guard let step = undone.popLast() else { return }
            done.append(step)
            take(step.after, from: step.before)
        }

        // A step on a board that is not open opens it, so what it changed is seen.
        private func take(_ to: Setup, from: Setup) {
            save(to.keeping(setup, since: from), from: setup)
            guard let changed = to.boards.first(where: { from.board($0.id) != $0 })?.id else { return }
            if changed != shown || [.general, .about].contains(page) { show(board: changed) }
        }

        private func save(_ setup: Setup, from before: Setup) {
            for old in before.boards {
                // A board whose profile changes or that goes gets its mutes back first, and its knobs start from their new jobs.
                if let new = setup.board(old.id), new.active == old.active, new.profiles.count == old.profiles.count { continue }
                engineQueue.async {
                    unmuteAll(old)
                    boardStates[old.id]?.mixer.forgetKnobs()
                }
            }
            shared.setSetup(setup)
            startBoards()
            menuBar?.refresh()
            if setup.apps != before.apps { look() }
            needsRefresh()
        }

        // MARK: What macOS has to allow

        func needsCapture(_ board: Board) -> Bool { board.profile.jobs.joined().contains(where: \.capturesSound) }

        // Asked for once something new needs it, not again with every change.
        private func askForWhatIsNew(_ after: Setup, since before: Setup) {
            guard !pretending else { return }
            let jobs = after.jobs.subtracting(before.jobs)
            // The Mac's volume too, on an output with none of its own, is set by capturing its sound.
            if jobs.contains(where: \.capturesSound) || jobs.contains(.master) && defaultDevice(input: false).map(hasVolume) == false { askForSound() }
            func pressing(_ setup: Setup) -> Set<String> {
                Set(setup.boards.flatMap { $0.enabled ? $0.profiles.flatMap { $0.buttons.values.joined() } : [] }.filter(postsKeys))
            }
            if !pressing(after).subtracting(pressing(before)).isEmpty, !CGPreflightPostEventAccess() { CGRequestPostEventAccess() }
        }

        // macOS asks the first time, and a yes works at once, in this TheeJ. After a no only System Settings can allow it.
        func askForSound() {
            guard !audioCaptureAllowed() else { return look() }
            requestAudioCapture { [weak self] granted in
                self?.look()
                guard !granted, menuBar?.alert(tr("audio_title"), tr("audio_text"), tr("open_settings"), tr("later")) == true else { return }
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!)
            }
        }

        // MARK: What a control does

        private var button: Int? { picked.flatMap { board?.buttonKey($0) } }
        private var isButton: Bool { picked.map { board?.isButton($0) == true } ?? false }
        private var jobs: [Target] { picked.map { board?.profile.jobs(of: $0) ?? [] } ?? [] }
        private var actions: [String] { held ?? button.flatMap { board?.profile.buttons[$0] } ?? [] }

        private func setJobs(_ jobs: [Target]) {
            guard let picked else { return }
            edit { $0.setJobs(jobs, of: picked) }
        }

        // One that still waits for its address or keys does nothing, so it is shown but not saved.
        private func setActions(_ actions: [String]) {
            guard let button else { return }
            let ready = actions.filter(validAction)
            held = ready == actions ? nil : actions
            edit { $0.profile.buttons[button] = ready.isEmpty ? nil : ready }
        }

        func flip(_ does: Item.Does) {
            switch does {
            case .job(let job): setJobs(jobs.contains(job) ? jobs.filter { $0 != job } : jobs + [job])
            case .otherApp: chooseApp { [weak self] id in if let self, !jobs.contains(.app(id)) { setJobs(jobs + [.app(id)]) } }
            case .action(let action):
                let kind = actionKind(action)
                if actions.contains(where: { actionKind($0) == kind }) { return setActions(actions.filter { actionKind($0) != kind }) }
                if ["open:", "close:"].contains(kind) { return chooseApp { [weak self] id in if let self { setActions(actions + [kind + id]) } } }
                setActions(actions + [action])
                if kind == "keys:" { recordKeys(actions.count - 1) }
            }
        }

        func remove(_ row: Int) {
            if isButton { setActions(actions.enumerated().filter { $0.offset != row }.map(\.element)) } else { setJobs(jobs.enumerated().filter { $0.offset != row }.map(\.element)) }
        }

        func reorder(_ row: Int, to: Int) {
            func moved<T>(_ list: [T]) -> [T] {
                var list = list
                list.insert(list.remove(at: row), at: to)
                return list
            }
            if isButton { setActions(moved(actions)) } else { setJobs(moved(jobs)) }
        }

        func clear() { if isButton { setActions([]) } else { setJobs([]) } }

        func setAction(_ row: Int, _ action: String) {
            guard actions.indices.contains(row) else { return }
            var actions = actions
            actions[row] = action
            setActions(actions)
        }

        func chooseAnotherApp(_ row: Int) {
            chooseApp { [weak self] id in if let self, actions.indices.contains(row) { setAction(row, actionKind(actions[row]) + id) } }
        }

        // Any app on disk but TheeJ.
        private func chooseApp(_ done: @escaping (String) -> Void) {
            let panel = NSOpenPanel()
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.allowedContentTypes = [.application]
            panel.prompt = tr("choose")
            panel.beginSheetModal(for: window) { response in
                guard response == .OK, let id = panel.url.flatMap({ Bundle(url: $0)?.bundleIdentifier }), id != Bundle.main.bundleIdentifier else { return }
                done(id)
            }
        }

        // Onto another control of its kind, which so stays the one picked.
        func moveJobs(from: Int, to: Int) {
            edit { $0.moveJobs(from: from, to: to) }
            pick(to)
        }

        func setArranging(_ on: Bool) {
            arranging = on
            needsRefresh()
        }

        func arrange(_ control: Int, _ move: Board.Move) { edit { $0.move(control, move) } }

        // MARK: Profiles

        // Nothing to undo: the board's own buttons, the menu and shortcuts switch it as well.
        func use(_ profile: Int) {
            leave()
            if [.general, .about].contains(page) { page = .controls }
            var setup = setup
            guard let index = shown.flatMap(setup.index), setup.boards[index].profiles.indices.contains(profile) else { return }
            setup.boards[index].active = profile
            if setup != self.setup { save(setup, from: self.setup) } else { needsRefresh() }
        }

        func addProfile() {
            guard let board else { return }
            leave()
            let count = board.profiles.count
            edit {
                $0.profiles.append($0.newProfile(tr("profile_n", ["n": count + 1])))
                $0.active = count
            }
            if [.general, .about].contains(page) { page = .controls }
            refresh()  // its row is there to open the card beside
            openProfile(count, isNew: true)
        }

        // Its name, shortcut and the rest, beside its row.
        func openProfile(_ profile: Int, isNew: Bool = false) {
            leave()
            guard let row = side?.row(profile) else { return }
            row.scrollToVisible(row.bounds)
            let popover = NSPopover()
            popover.contentViewController = NSViewController()
            popover.contentViewController?.view = CardView()
            popover.hasFullSizeContent = true  // under its arrow too
            popover.behavior = .transient
            popover.delegate = self
            profileCard = (profile, isNew, popover)
            showProfileCard()
            popover.show(relativeTo: row.bounds, of: row, preferredEdge: .maxX)
            popover.contentViewController?.view.window?.autorecalculatesKeyViewLoop = true
        }

        func popoverWillClose(_ notification: Notification) {
            guard let card = profileCard, notification.object as? NSPopover === card.popover else { return }
            card.popover.contentViewController?.view.window?.makeFirstResponder(nil)
            stopRecording()
            profileCard = nil
        }

        func showProfileCard() {
            guard let (profile, isNew, popover) = profileCard, let view = popover.contentViewController?.view as? CardView else { return }
            guard let board, board.profiles.indices.contains(profile) else { return popover.close() }
            view.show(card(board, profile, isNew: isNew))
            popover.contentSize = view.size
        }

        func name(_ profile: Int, _ name: String) { edit { if $0.profiles.indices.contains(profile) { $0.profiles[profile].name = name } } }

        func removeProfile(_ profile: Int) {
            leave()
            guard let board, board.profiles.count > 1 else { return }
            confirm(tr("remove_named", ["name": board.profiles[profile].name]), tr("remove_profile_info")) { [weak self] in
                self?.edit { board in
                    guard board.profiles.indices.contains(profile), board.profiles.count > 1 else { return }
                    board.profiles.remove(at: profile)
                    if board.active > profile || board.active == board.profiles.count { board.active -= 1 }
                }
            }
        }

        // A WeeJ or TheeJ profile file, or deej's config, in place of a new profile.
        func importProfile(over profile: Int) {
            leave()
            guard let board else { return }
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.json, .yaml]
            panel.beginSheetModal(for: window) { [weak self] response in
                guard let self, response == .OK, let url = panel.url else { return }
                take((try? Data(contentsOf: url)).flatMap { importedProfile($0, for: board) }, over: profile)
            }
        }

        func take(_ imported: (profile: Profile, skipped: [String])?, over profile: Int) {
            guard let imported else {
                news = tr("import_failed")
                return needsRefresh()
            }
            edit { if $0.profiles.indices.contains(profile) { $0.profiles[profile] = imported.profile } }
            news = imported.skipped.isEmpty ? nil : tr("import_skipped", ["items": imported.skipped.joined(separator: ", ")])
        }

        func exportProfile(_ profile: Int) {
            leave()
            guard let board, let data = profileFile(board.profiles[profile], of: board) else { return }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            // Finder shows a colon in a file name as a slash, and a slash can't be in one.
            panel.nameFieldStringValue =
                "\(board.name) - \(board.profiles[profile].name)".components(separatedBy: CharacterSet(charactersIn: "/:")).joined(separator: "_") + ".json"
            panel.beginSheetModal(for: window) { [weak self] response in
                guard response == .OK, let url = panel.url else { return }
                do {
                    try data.write(to: url)
                } catch {
                    log("Could not export the profile: \(error.localizedDescription)", for: board.id)
                    self?.news = tr("profile.export_failed")
                    self?.needsRefresh()
                }
            }
        }

        func confirm(_ message: String, _ info: String, then action: @escaping () -> Void) {
            let alert = NSAlert()
            alert.messageText = message
            alert.informativeText = info
            alert.addButton(withTitle: tr("remove")).hasDestructiveAction = true
            alert.addButton(withTitle: tr("cancel"))
            alert.beginSheetModal(for: window) { if $0 == .alertFirstButtonReturn { action() } }
        }

        // MARK: Shortcuts

        func recordKeys(_ row: Int) {
            record("keys", clashes: nil) { [weak self] in self?.setAction(row, $0.map(keysAction) ?? "keys:") }
        }

        // Every shortcut is off meanwhile, so pressing one records it instead of switching. A second click stops.
        func record(_ id: String, clashes: ((Shortcut) -> Bool)?, _ done: @escaping (Shortcut?) -> Void) {
            let again = recording?.id == id
            (profileCard?.popover.contentViewController?.view.window ?? window).makeFirstResponder(nil)
            stopRecording()
            needsRefresh()
            guard !again else { return }
            registerHotKeys(nil)
            let new = Recording(id, clashes: clashes, done: done)
            new.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.record(event)
                return nil
            }
            recording = new
        }

        // Needing Command or Control keeps a profile's shortcut from swallowing typing in every app. One that is refused says why, and
        // recording goes on for another try.
        func record(_ event: NSEvent) {
            guard let recording else { return }
            let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
            let shortcut = Shortcut(keyCode: event.keyCode, modifiers: flags.rawValue, key: event.characters(byApplyingModifiers: []) ?? "")
            if Int(event.keyCode) == kVK_Escape { return stopRecording() }
            if Int(event.keyCode) == kVK_Delete, flags.isEmpty {
                stopRecording()
                return recording.done(nil)
            }
            if let clashes = recording.clashes {
                recording.refused = nil
                if shortcut.key.isEmpty || flags.isDisjoint(with: [.command, .control]) {
                    recording.refused = tr("shortcut_tip")
                } else if clashes(shortcut) {
                    recording.refused = tr("shortcut.clash")
                } else if let probe = registerHotKey(shortcut, id: probeHotKey) {
                    UnregisterEventHotKey(probe)
                } else {
                    recording.refused = tr("shortcut.taken")
                }
                guard recording.refused == nil else {
                    NSSound.beep()
                    return needsRefresh()
                }
            }
            stopRecording()
            recording.done(shortcut)
        }

        func stopRecording() {
            guard let recording else { return }
            recording.monitor.map(NSEvent.removeMonitor)
            self.recording = nil
            registerHotKeys(setup)
            needsRefresh()
        }

        // MARK: The board itself

        func reconnect() {
            guard let board else { return }
            if board.type.isMIDI { midi?.reconnect(board.id) } else { shared.requestReconnect(board.id) }
        }

        func removeBoard() {
            guard let board else { return }
            confirm(tr("remove_named", ["name": board.name]), tr("device.remove_info")) { [weak self] in
                self?.leave()
                self?.page = .controls
                self?.change { $0.boards.removeAll { $0.id == board.id } }
            }
        }

        // The first DIY board's port, when one was given as TheeJ started, else the board's own. Empty finds it by itself.
        func forcedPort(_ board: Board) -> String? {
            board.type == .diy && setup.boards.first { $0.type == .diy }?.id == board.id ? portOverride : nil
        }

        func port(of board: Board) -> String { forcedPort(board) ?? board.port }

        // Where a board can be: Automatic or a serial port for a DIY board, a MIDI input for any other, Automatic finding the
        // SMC-Mixer. A port another board is set to says so, and one that is set but gone stays.
        func ports(_ type: BoardType, _ value: String, besides id: String?) -> [(title: String, port: String)] {
            let others = setup.boards.filter { $0.id != id && $0.type.isMIDI == type.isMIDI }
            let ports = type == .diy ? reach.ports : reach.inputs
            return [(tr(type == .midi ? "device.pick_input" : "port_auto"), "")]
                + (ports + (value.isEmpty || ports.contains(value) ? [] : [value])).map { port in
                    (others.first { $0.port == port }.map { tr("device.used_by", ["port": short(port), "board": $0.name]) } ?? short(port), port)
                }
        }
    }

    func short(_ port: String) -> String { port.hasPrefix("/dev/cu.") ? String(port.dropFirst(8)) : port }

    // What a popover holds: the card on its own colour, also under the arrow, with the keys a text field needs.
    final class CardView: NSView {
        private var card: Flat?
        var size: NSSize { card?.frame.size ?? .zero }

        func show(_ new: Flat) {
            if let card, patch(card, with: new) { return }
            card?.removeFromSuperview()
            card = new
            addSubview(new)
        }

        override var isFlipped: Bool { true }
        override func layout() {
            super.layout()
            card?.setFrameOrigin(safeAreaRect.origin)
        }
        override func draw(_ dirty: NSRect) { fill(bounds, 0, UI.panel) }
        override func performKeyEquivalent(with event: NSEvent) -> Bool { editingKey(event) || super.performKeyEquivalent(with: event) }
    }
#endif
