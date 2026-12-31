#if canImport(AppKit)
    import AppKit

    extension Desk {
        // MARK: Adding boards

        // A sheet. With the boards counted at the start, its title says which one it is.
        func addBoard() {
            guard window.attachedSheet == nil, run == nil else { return }
            leave()
            let sheet = EditingWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
            sheet.isReleasedWhenClosed = false
            sheet.autorecalculatesKeyViewLoop = true
            let view = AddBoard(
                Desk.toSetUp.map { tr("setup.board", ["n": $0.done + 1, "of": $0.total]) } ?? tr("add.title"), .diy,
                ports: { [weak self] type, port in self?.ports(type, port, besides: nil) ?? [] }, look: { [weak self] in self?.look() }
            ) { [weak self, weak sheet] board in
                if let sheet { self?.window.endSheet(sheet) }
                self?.add(board)
            }
            sheet.setContentSize(view.frame.size)
            sheet.contentView = view
            sheet.initialFirstResponder = view.name
            window.beginSheet(sheet)
        }

        // An SMC-Mixer's controls are known. Any other board goes on to be calibrated.
        func add(_ new: Board?) {
            guard let new else {
                Desk.toSetUp = nil
                return
            }
            var id = ""
            change { setup in
                id = nextBoardID(setup.added)
                var board = new
                (board.id, board.name) = (id, new.name.trimmingCharacters(in: .whitespaces))
                board.profiles = [board.newProfile(tr("default_profile"))]
                setup.boards.append(board)
                setup.added += 1
            }
            page = .controls
            show(board: id)
            Desk.toSetUp?.done += 1
            if new.type == .smc { nextInSetup() } else { calibrate() }
        }

        // While the boards counted at the start are added, the next one follows the last one's calibration.
        private func nextInSetup() {
            guard let setup = Desk.toSetUp else { return }
            if setup.done < setup.total { addBoard() } else { Desk.toSetUp = nil }
        }

        // MARK: Calibration

        // The controls given, or every one, of the board shown. It says what to do in the drawer's place, and until Finish
        // everything stays as it was.
        func calibrate(_ controls: [Int]? = nil) {
            leave()
            endRun()
            guard let board, board.type != .smc, !board.controls.isEmpty else { return }
            page = .controls
            run = CalWizard(board, controls: controls ?? Array(board.controls.indices))
            shared.setCalibrating(board.id)
            needsRefresh()
        }

        // Every way out of a run ends here, so the board never stays silenced.
        func endRun() {
            guard run != nil else { return }
            run = nil
            shared.setCalibrating(nil)
            needsRefresh()
        }

        // The board's frames and presses, from the engine.
        func feed(_ id: String, _ raw: [Int]) { step(id) { $0.feed(raw) } }
        func press(_ id: String, _ key: Int) { step(id) { $0.press(key) } }

        private func step(_ id: String, _ change: (inout CalWizard) -> Void) {
            guard id == shown, let before = run else { return }
            var run = before
            change(&run)
            self.run = run
            // A control found plays a sound: the user is watching the board, not the screen.
            if run.position != before.position || run.count != before.count { NSSound(named: "Tink")?.play() }
            if run.position != before.position || run.count != before.count || run.stage != before.stage || run.warning != before.warning { needsRefresh() }
        }

        private func finish() {
            guard let run else { return }
            edit { $0.controls = run.result }
            endRun()
            nextInSetup()
        }

        func guide(_ board: Board, _ run: CalWizard, connected: Bool = true) -> Guide {
            let name = run.current.map(board.controlName) ?? "", total = run.order.count
            let cancel = push(tr("cancel")) { [weak self] in
                self?.endRun()
                self?.nextInSetup()
            }
            let again = push(tr("wizard.redo")) { [weak self] in
                self?.run?.redo()
                self?.needsRefresh()
            }
            let skip = push(tr("skip")) { [weak self] in
                self?.run?.skip()
                self?.needsRefresh()
            }
            let skipAll = push(tr("wizard.skip_all")) { [weak self] in
                self?.run?.skipAll()
                self?.finish()
            }
            skipAll.toolTip = tr("wizard.skip_all_tip")
            let next = push(tr("add.next"), .lead) { [weak self] in
                self?.run?.next()
                self?.needsRefresh()
            }
            let finish = push(tr("finish"), .lead) { [weak self] in self?.finish() }
            (cancel.keyEquivalent, next.keyEquivalent, finish.keyEquivalent) = ("\u{1b}", "\r", "\r")
            let (title, note, leading, trailing): (String, String, [Push], [Push]) =
                switch run.stage {
                case .zero: (tr("wizard.zero"), tr("wizard.zero_note"), run.canSkipAll ? [cancel, skipAll] : [cancel], [next])
                case .full: (tr("wizard.full"), tr("calibrate.note"), [cancel, again], [next])
                case .find: (tr("wizard.find", ["name": name]), tr("wizard.step", ["i": run.position + 1, "n": total]), [cancel, again], [skip])
                case .press: (tr("wizard.press", ["name": name]), tr("wizard.count", ["n": run.count, "of": 3]), [cancel, run.canSkipAll ? skipAll : again], [skip])
                case .done: (tr("wizard.done"), tr("wizard.done_note"), [cancel], [finish])
                }
            let warning: String? =
                switch run.warning {
                case .wrong(let other)?: tr("wizard.wrong", ["other": board.controlName(other), "name": name])
                case .mismatch?: tr("wizard.mismatch", ["name": name])
                case .nothing?: tr("wizard.nothing")
                case .unswept?: tr("wizard.unswept")
                case nil: connected ? nil : tr("wizard.waiting", ["name": board.name])
                }
            return Guide(title, warning ?? note, warn: warning != nil, done: run.position, of: total, leading: leading, trailing: trailing)
        }

        func arrows(_ board: Board, _ control: Int) -> ArrangeBar {
            ArrangeBar(
                board.controlName(control), can: Set(Board.Move.allCases.filter { board.canMove(control, $0) }), { [weak self] in self?.arrange(control, $0) },
                { [weak self] in self?.setArranging(false) })
        }
    }
#endif
