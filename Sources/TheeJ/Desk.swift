#if canImport(AppKit)
    import AppKit

    enum Page { case controls, lights, settings, general, about, count }  // count: how many boards, asked while there are none

    // The app's one window: the open board's profiles at the side, the boards in the head, the board on its plate, and under it what
    // the picked control does. It is made as it opens and let go as it closes. What it shows is made anew after a change and patched
    // into the views on screen; the board's levels go to its drawing alone.
    final class Desk: NSObject, NSWindowDelegate, NSPopoverDelegate {
        // What stays while the window is closed.
        private static var last: String?
        private static var picks: [String: Int] = [:]
        static var toSetUp: (total: Int, done: Int)?  // the boards counted at the start, while they are added one by one

        let window = largeWindow()
        var page = Page.controls
        private(set) var shown: String?
        var picked: Int? { didSet { if let shown { Desk.picks[shown] = picked } } }
        var arranging = false
        var levels = Levels()  // of the board shown
        private var asking: Timer?  // for them, every second
        var touched: Int?
        var reach = Reach()
        var news: String?  // what the last import left out, or why it or an export failed
        var held: [String]?  // the picked button's actions, while one of them still waits for its address or keys
        var recording: Recording?
        var run: CalWizard?  // finds the shown board's controls, in place of the drawer
        var profileCard: (profile: Int, isNew: Bool, popover: NSPopover)?
        var m1ddcAsked = false  // Terminal is installing it, so its button looks again
        var (done, undone): ([Step], [Step]) = ([], [])

        private var root: Box!
        private(set) var side: Side?
        private(set) var head: Flat?
        private var notice: Notice?
        private(set) var stage: Stage?
        private(set) var lower: Flat?  // the drawer, the hint, the calibration's guide or the arrows
        private(set) var body: Flat?  // a page of its own instead of the board
        private var wide = true  // the sidebar as last drawn
        private var waiting = false
        private var untouch: DispatchWorkItem?

        override init() {
            super.init()
            window.delegate = self
            window.step = { [weak self] forth in forth ? self?.redo() : self?.undo() }
            root = Box([]) { [weak self] in self?.place($0) }
            window.contentView = root
        }

        // MARK: Opening and closing

        func open(_ page: Page? = nil) {
            if let page { self.page = page }
            if !window.isVisible {
                window.center()
                window.setFrameAutosaveName("desk")
                watchDevices
            }
            look()
            refresh()
            NSApp.setActivationPolicy(.regular)  // while it is open, so Cmd-Tab can switch back to it
            present(window)
        }

        func windowDidBecomeKey(_ notification: Notification) { look() }

        // Else closing the window or going to another app while recording would leave every shortcut off.
        func windowDidResignKey(_ notification: Notification) {
            if window.attachedSheet == nil, profileCard == nil { stopRecording() }
        }

        func windowDidChangeOcclusionState(_ notification: Notification) { watch() }

        func windowDidResize(_ notification: Notification) {
            window.placeButtons()
            if wide == isThin { refresh() }
        }

        func windowWillClose(_ notification: Notification) {
            leave()
            Desk.toSetUp = nil
            endRun()
            shared.setWatching(nil)
            asking?.invalidate()
            NSApp.setActivationPolicy(.accessory)
            if menuBar?.desk === self { menuBar?.desk = nil }
        }

        // MARK: What it shows

        var setup: Setup { shared.config().setup }
        var board: Board? { shown.flatMap(setup.board) }

        // Whatever is being typed, recorded or edited beside the board counts before something else is shown.
        func leave() {
            window.makeFirstResponder(nil)
            stopRecording()
            profileCard?.popover.close()
            (held, arranging, news) = (nil, false, nil)
        }

        func go(_ page: Page) {
            leave()
            self.page = page
            needsRefresh()
        }

        func show(board id: String) {
            guard run == nil else { return }
            leave()
            if id != shown { (shown, levels, touched) = (id, Levels(), nil) }
            picked = Desk.picks[id]
            if [.general, .about, .count].contains(page) { page = .controls }
            needsRefresh()
        }

        func pick(_ control: Int?) {
            if control != picked { held = nil }
            picked = control
            needsRefresh()
        }

        // Read again: the devices, screens and apps it names.
        func look() {
            guard !pretending else { return }
            let now = Reach.now(setup, m1ddc: reach.m1ddc)
            if now != reach {
                reach = now
                needsRefresh()
            }
            checkM1ddc()
        }

        func live(_ board: Board) -> Live {
            let status = shared.status(board.id)
            var live = Live()
            live.link = status.link(board, set: !port(of: board).isEmpty)
            live.port = short(status.port ?? port(of: board))
            live.blockedApps = reach.blocked
            (live.missing, live.devices, live.screens) = (reach.missing, reach.devices, reach.screens)
            if board.id == shown { (live.levels, live.touched) = (levels, touched) }
            return live
        }

        // MARK: The board moving

        func show(_ levels: Levels, of id: String) {
            guard id == shown else { return }
            self.levels = levels
            showLevels()
        }

        func showLevels() {
            guard let board else { return }
            let live = live(board)
            stage?.show(live)
            (body as? LightsPage)?.show(live)
            if let picked { (lower as? Drawer)?.show(face(board, picked, live)) }
        }

        // A control moved or was pressed: it lights for a second and is picked, unless something is being typed or recorded.
        func touch(_ id: String, _ control: Int) {
            guard id == shown, page == .controls, run == nil else { return }
            touched = control
            untouch?.cancel()
            let over = DispatchWorkItem { [weak self] in
                self?.touched = nil
                self?.showLevels()
            }
            untouch = over
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: over)
            if picked != control, !busy { pick(control) } else { showLevels() }
        }

        // Something that must not be taken from under the hands. An empty search field is not typing.
        var busy: Bool {
            let editor = window.firstResponder as? NSText
            let typing = editor.map { !($0.delegate is NSSearchField && $0.string.isEmpty) } ?? false
            return typing || recording != nil || window.attachedSheet != nil || profileCard != nil
        }

        // Levels are sent only while they are on screen, and the first ones asked for.
        private func watch() {
            let id = window.occlusionState.contains(.visible) && (run != nil || [.controls, .lights].contains(page)) ? shown : nil
            guard id != shared.config().watching else { return }
            shared.setWatching(id)
            asking?.invalidate()
            guard let id else { return }
            let ask = { engineQueue.async { if let state = boardStates[id] { showLive(id, state) } } }
            ask()
            // A MIDI board's knobs not turned yet show their jobs' levels, which change without them.
            if board?.type.isMIDI == true { asking = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in ask() } }
        }

        // MARK: Drawing it

        // Once the click or key that changed something is over, so nothing is taken from under it.
        func needsRefresh() {
            guard !waiting else { return }
            waiting = true
            RunLoop.main.perform(inModes: [.default, .modalPanel]) { [weak self] in
                guard self?.waiting == true else { return }
                self?.refresh()
            }
        }

        private var isThin: Bool { prefs.bool(forKey: "thinSidebar") || window.contentLayoutRect.width < Desk.room }
        private static let room: CGFloat = 1140  // under this a wide sidebar takes too much from the board

        // A setup changed from anywhere can take away what is shown.
        private func settle(_ setup: Setup) {
            if shown.flatMap(setup.board) == nil {
                shown = Desk.last.flatMap(setup.board)?.id ?? setup.boards.first { shared.status($0.id).connected }?.id ?? setup.boards.first?.id
                (levels, held, arranging) = (Levels(), nil, false)
                endRun()
                picked = shown.flatMap { Desk.picks[$0] }
            }
            Desk.last = shown
            guard let board else {
                if ![.general, .about].contains(page) { page = .count }
                return
            }
            if page == .count || page == .lights && board.type != .smc { page = .controls }
            if let picked, !(board.controls.indices.contains(picked) || board.type == .smc && smcButtonOrder.contains(picked)) { self.picked = nil }
            if arranging, picked == nil { picked = board.rows.first?.first }
        }

        func refresh() {
            waiting = false
            let setup = setup
            settle(setup)
            var board = board
            // An action that still waits for its address or keys is shown, though not saved.
            if let held, let button = picked.flatMap({ board?.buttonKey($0) }) { board?.profile.buttons[button] = held.isEmpty ? nil : held }
            let live = board.map(live), old = wide
            wide = !isThin
            let first = page == .count
            put(
                &side,
                first
                    ? nil
                    : Side(
                        board, page: page, thin: !wide, update: availableUpdate() != nil, quiet: run != nil,
                        Side.Does(
                            profile: { [weak self] in self?.use($0) }, edit: { [weak self] in self?.openProfile($0) }, add: { [weak self] in self?.addProfile() },
                            general: { [weak self] in self?.go(.general) }, about: { [weak self] in self?.go(.about) })))
            put(&head, first ? nil : headView(setup, board, live))
            let open = [.controls, .lights, .settings].contains(page)
            put(&notice, page == .controls && run == nil && !arranging ? board.flatMap { notice($0, live!) } : nil)
            if page == .controls, open, let board, let live {
                let stage = Stage(board, live, picked: run == nil ? picked : finding, mode: mode)
                stage.onPick = { [weak self] in if self?.run == nil { self?.pick($0) } }
                stage.onMoveJobs = { [weak self] in self?.moveJobs(from: $0, to: $1) }
                stage.onMove = { [weak self] in self?.arrange($0, $1) }
                stage.onPlace = { [weak self] control, row, place in self?.edit { $0.place(control, row: row, at: place) } }
                stage.onDone = { [weak self] in self?.setArranging(false) }
                put(&self.stage, stage)
                put(&lower, lowerView(board, live))
                put(&body, nil)
            } else {
                put(&self.stage, nil)
                put(&lower, nil)
                put(&body, pageView(board, live))
            }
            place(root.frame.size)
            if old != wide, window.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { fade() }
            window.title =
                page == .count
                ? appName
                : page == .general
                    ? tr("tab.general") : page == .about ? tr("tab.about") : run != nil ? tr("wizard.title", ["name": board?.name ?? ""]) : board?.name ?? appName
            // The head says it already. The Window menu, Mission Control and VoiceOver still tell it.
            window.titleVisibility = head == nil ? .visible : .hidden
            showProfileCard()
            watch()
        }

        // The new view into the one on screen, or instead of it where the two are not alike.
        private func put<T: Flat>(_ slot: inout T?, _ new: T?) {
            if let old = slot, let new, patch(old, with: new) { return }
            slot?.removeFromSuperview()
            slot = new
            new.map { root.addSubview($0) }
        }

        // In another language every word changes, also those a view only takes as it is made.
        func speak(_ language: Language) {
            leave()
            prefs.set(language.rawValue, forKey: "language")
            put(&side, nil)
            put(&head, nil)
            put(&notice, nil)
            put(&stage, nil)
            put(&lower, nil)
            put(&body, nil)
            menuBar?.refresh()
            NSApp.mainMenu = mainMenu(menuBar)
            needsRefresh()
        }

        private func fade() {
            root.wantsLayer = true
            let fade = CATransition()
            fade.duration = 0.15
            root.layer?.add(fade, forKey: nil)
        }

        private var mode: Stage.Mode {
            guard let run else { return arranging ? .arrange : .use }
            let ends = run.stage == .zero || run.stage == .full
            let want = ends ? run.order.filter { run.controls[$0].kind != .button } : [finding].compactMap { $0 }
            return .calibrate(want: Set(want), found: Set(run.order[..<run.position]))
        }

        // The one control calibration asks for, once every knob and fader has been read at both ends.
        private var finding: Int? { run.flatMap { $0.stage == .find || $0.stage == .press ? $0.current : nil } }

        private func place(_ size: NSSize) {
            let x = side == nil ? 0 : wide ? Side.wide : Side.thin, w = size.width - x
            side?.set(0, 0, x, size.height)
            head?.set(x, 0, w, Head.height)
            // The count of the first run stands alone, under the window's buttons.
            let top = head == nil ? 52 : Head.height
            body?.set(x, top, w, size.height - top)
            guard let stage, let lower else {
                side?.shelf = 0
                return
            }
            var above = Head.height
            if let notice {
                notice.set(x + 20, above, w - 40, 48)
                above += 60
            }
            // The board comes first: the drawer gives way before the plate loses a word.
            let plate = Stage.needed(stage.board, stage.live, width: w - 40)
            let tall = lower is ArrangeBar ? 184 : max(min(size.height * 0.332, size.height - above - 16 - plate), 196)
            lower.set(x, size.height - tall, w, tall)
            side?.shelf = tall
            stage.set(x + 20, above, w - 40, size.height - tall - above - 16)
        }

        // MARK: Its parts

        private func headView(_ setup: Setup, _ board: Board?, _ live: Live?) -> Flat {
            let turn = { [weak self] in self?.turnSide() ?? () }
            // A board being calibrated is the title, and the way out is Cancel.
            if let board, let live, run != nil {
                let side = sideButton(thin: !wide, turn), card = BoardCard(board, live)
                card.heading = tr("wizard.title", ["name": board.name])
                card.setAccessibilityRole(.staticText)
                card.setAccessibilityLabel(card.heading)
                return Box([side, card]) { _ in
                    side.set(20, Head.mid - 18, 36, 36)
                    card.set(60, 8, card.wide, BoardCard.tall)
                }
            }
            let open = ![.general, .about].contains(page)
            var pages: [(page: Page, name: String, symbol: String)] = []
            if open, let board {
                pages = [(.controls, tr("page.controls"), "slider.vertical.3"), (.settings, tr("settings"), "wrench.adjustable")]
                if board.type == .smc { pages.insert((.lights, tr("page.lights"), "lightbulb"), at: 1) }
            }
            var does = Head.Does(
                side: turn, add: { [weak self] in self?.addBoard() }, undo: { [weak self] in self?.undo() }, redo: { [weak self] in self?.redo() },
                arrange: { [weak self] in self?.setArranging(true) })
            does.board = { [weak self] in self?.show(board: setup.boards[$0].id) }
            does.page = { [weak self] in self?.go(pages[$0].page) }
            return Head(
                setup.boards.map { ($0, self.live($0)) }, shown: open ? board.flatMap { setup.index(of: $0.id) } : nil, pages: pages.map { ($0.name, $0.symbol) },
                page: pages.firstIndex { $0.page == page } ?? -1, undoable: page == .about ? nil : (!done.isEmpty, !undone.isEmpty),
                arrange: open && page == .controls && !arranging && board?.type != .smc && board?.controls.isEmpty == false, thin: !wide, does)
        }

        // Thin or wide, as it is kept. In a small window, a wide one needs the window to grow.
        private func turnSide() {
            let thin = wide
            prefs.set(thin, forKey: "thinSidebar")
            if !thin, window.contentLayoutRect.width < Desk.room, let screen = window.screen?.visibleFrame, screen.width >= Desk.room {
                var frame = window.frame
                frame.size.width = Desk.room
                frame.origin.x = max(min(frame.minX, screen.maxX - frame.width), screen.minX)
                window.setFrame(frame, display: true)
            }
            needsRefresh()
        }

        private func lowerView(_ board: Board, _ live: Live) -> Flat {
            if let run { return guide(board, run, connected: live.link == .connected) }
            if arranging, let picked { return arrows(board, picked) }
            guard let picked else { return pickHint(board) }
            return Drawer(
                board, live, picked, apps: reach.apps, listening: recording?.id == "keys",
                Drawer.Does(
                    pick: { [weak self] in self?.flip($0) }, remove: { [weak self] in self?.remove($0) }, move: { [weak self] in self?.reorder($0, to: $1) },
                    set: { [weak self] in self?.setAction($0, $1) }, record: { [weak self] in self?.recordKeys($0) },
                    choose: { [weak self] in self?.chooseAnotherApp($0) }, clear: { [weak self] in self?.clear() }))
        }

        // The one thing to know about the board: the news, what keeps it from working, or what is left to do.
        private func notice(_ board: Board, _ live: Live) -> Notice? {
            if let news {
                return Notice(
                    "info.circle", UI.warn, news,
                    push(tr("ok")) { [weak self] in
                        self?.news = nil; self?.needsRefresh()
                    })
            }
            let reconnect = push(tr("reconnect")) { [weak self] in self?.reconnect() }
            switch live.link {
            case .searching: return Notice("magnifyingglass", UI.ink2, tr("notice.searching", ["name": board.name]))
            case .unplugged: return Notice("cable.connector.slash", UI.ink2, tr("notice.unplugged", ["name": board.name]))
            case .busy: return Notice("exclamationmark.triangle", UI.warn, tr("notice.busy", ["port": live.port]), reconnect)
            case .failed: return Notice("exclamationmark.triangle", UI.warn, tr("notice.failed", ["port": live.port]), reconnect)
            case .connected, .off: break
            }
            let lost = board.type == .smc ? [] : board.controls.indices.filter { board.controls[$0].input == nil }
            if live.link == .connected, !lost.isEmpty {
                return Notice(
                    "exclamationmark.triangle", UI.warn, plural("notice.calibrate", lost.count),
                    Push(tr("calibrate"), .lead) { [weak self] in self?.calibrate(lost) })
            }
            guard live.blockedApps, needsCapture(board) else { return nil }
            return Notice("lock.fill", UI.warn, tr("notice.permission"), push(tr("open_settings")) { [weak self] in self?.askForSound() })
        }

        private func pageView(_ board: Board?, _ live: Live?) -> Flat {
            switch page {
            case .lights: LightsPage(board!, live!) { [weak self] name in self?.edit { $0.lights = parseLightPattern(name) } }
            case .settings: boardPage(board!, live!)
            case .general: generalPage()
            case .about: aboutPage()
            case .count, .controls: countPage()
            }
        }
    }

    // As large as the window is meant to be, where the screen has room. Its empty toolbar only gives the window's buttons their place:
    // a title bar's own items cannot be as large as the boards.
    func largeWindow() -> EditingWindow {
        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1280, height: 832)
        let window = EditingWindow(
            contentRect: NSRect(x: 0, y: 0, width: min(1280, screen.width), height: min(832, screen.height)),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.autorecalculatesKeyViewLoop = true  // Tab goes on to what a change adds
        window.title = appName
        window.backgroundColor = UI.window
        window.toolbar = NSToolbar(identifier: "main")
        window.toolbarStyle = .unified
        window.contentMinSize = NSSize(width: 960, height: 660)  // after the toolbar, which else adds its own height
        window.titlebarSeparatorStyle = .none
        window.titlebarAppearsTransparent = true
        window.placeButtons()
        return window
    }

    // A menu bar app is never frontmost on its own, and activation can be refused once the user has moved to another app (as by the
    // end of a calibration), hence ordering front regardless.
    func present(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
#endif
