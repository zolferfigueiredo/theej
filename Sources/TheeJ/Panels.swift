#if canImport(AppKit)
    import AppKit

    // MARK: Add a board

    // Its type as a picture, and a drawing that grows with the counts beside it. An SMC-Mixer's controls are known, so it is just
    // added; any other goes on to be calibrated.
    final class AddBoard: Flat, NSTextFieldDelegate {
        private static let examples = [
            Board.make(id: "", name: "", type: .diy, knobs: 5, buttons: 4, profileName: ""), Board.make(id: "", name: "", type: .smc, profileName: ""),
            Board.make(id: "", name: "", type: .midi, knobs: 4, faders: 4, buttons: 4, profileName: ""),
        ]
        private(set) var board: Board  // as it would be added
        private var counts: [Int]
        private let ports: (BoardType, String) -> [(title: String, port: String)], look: () -> Void
        private let title: NSTextField, about = text("", UI.body, .regular, UI.ink2, lines: 2)
        private let plate = Box(), cancel: Push, add: Push
        private var cards: [Choice] = [], names: [NSTextField] = [], controls: [NSView] = [], notes: [NSTextField] = []

        // look reads the ports anew.
        init(
            _ heading: String, _ type: BoardType, name: String = "", counts: [Int] = [4, 0, 0], ports: @escaping (BoardType, String) -> [(title: String, port: String)],
            look: @escaping () -> Void = {}, _ done: @escaping (Board?) -> Void = { _ in }
        ) {
            board = Board(id: "", name: name, type: type)
            (self.counts, self.ports, self.look) = (counts, ports, look)
            title = text(heading, UI.large, .semibold)
            var add = {}
            self.add = Push("", .lead) { add() }
            cancel = push(tr("cancel")) { done(nil) }
            (self.add.keyEquivalent, cancel.keyEquivalent) = ("\r", "\u{1b}")
            super.init(frame: .zero)
            add = { [weak self] in if let self, ready { done(board) } }
            [title, about, plate, cancel, self.add].forEach(addSubview)
            plate.paint = { [weak self] r in
                fill(r, UI.r2, UI.plate)
                edge(r, UI.r2, UI.line)
                if let self { Stage.mini(board, in: r.insetBy(dx: 26, dy: 30), ink: UI.ink) }
            }
            pick(type)
        }

        required init?(coder: NSCoder) { nil }

        var name: NSTextField { controls[0] as! NSTextField }

        private var ready: Bool {
            !board.name.trimmingCharacters(in: .whitespaces).isEmpty && !board.controls.isEmpty && (board.type != .midi || !board.port.isEmpty)
        }

        // The SMC-Mixer plugged in is found by itself, Master before Private.
        private func pick(_ type: BoardType) {
            let mixers = ports(.smc, "").map(\.port).filter(isSMCName)
            (board.type, board.port) = (type, type == .smc ? mixers.first { $0.lowercased().hasSuffix("master") } ?? mixers.first ?? "" : "")
            refresh()
        }

        private func refresh() {
            let type = board.type, list = ports(type, board.port)
            board.controls = Board.make(id: "", name: "", type: type, knobs: counts[0], faders: counts[1], buttons: counts[2], profileName: "").controls
            patch(
                &cards, in: self,
                with: AddBoard.examples.map { example in
                    Choice(
                        tr("device.type.\(example.type.rawValue)"), on: example.type == type, picture: 52,
                        { r in Stage.mini(example, in: NSRect(x: r.midX - 44, y: r.minY, width: 88, height: r.height), ink: UI.ink.withAlphaComponent(0.9)) }
                    ) { [weak self] in self?.pick(example.type) }
                })
            about.stringValue = tr("add.type_note.\(type.rawValue)")
            let port = popup(list.map(\.title), list.firstIndex { $0.port == board.port } ?? 0, 210) { [weak self] i in
                self?.board.port = list[i].port
                self?.refresh()
            }
            port.setAccessibilityLabel(tr("port"))
            let again = iconPush("arrow.clockwise", tr("refresh")) { [weak self] in
                self?.look()
                self?.refresh()
            }
            let baud = popup(baudRates.map(String.init), baudRates.firstIndex(of: board.baud) ?? 0, 110) { [weak self] i in self?.board.baud = baudRates[i] }
            let steps = [tr("knobs"), tr("list.faders"), tr("list.buttons")].enumerated().map { kind, name in
                CountStep(name, counts[kind]) { [weak self] n in
                    self?.counts[kind] = n
                    self?.refresh()
                }
            }
            let made: [NSView] = controls.isEmpty ? [field(board.name, 250, hint: tr("add.name_hint"))] : [controls[0]]
            let rows: [(String, NSView, String)] =
                [
                    (tr("name"), made[0], ""),
                    (tr("port"), Beside([port, again]), type == .midi ? "" : tr(type == .diy ? "port_note" : "mixer_port_note")), (tr("baud_rate"), baud, tr("baud_note")),
                ] + zip([tr("knobs"), tr("list.faders"), tr("list.buttons")], steps).map { ($0, $1, "") }
            baud.isHidden = type != .diy
            steps.forEach { $0.isHidden = type == .smc }
            if controls.isEmpty {
                // Return goes to the button that adds, so the field itself does nothing with it.
                (name(made[0]).act, name(made[0]).delegate) = (nil, self)
                (names, controls, notes) = (rows.map { text($0.0, UI.body, .medium) }, rows.map(\.1), rows.map { text($0.2, UI.small, .regular, UI.ink2, lines: 2) })
                for (label, control) in zip(names, controls) { (control as? NSControl)?.setAccessibilityLabel(label.stringValue) }
                (names + controls + notes).forEach(addSubview)
            } else {
                for i in rows.indices {
                    if i > 0 { patch(&controls[i], in: self, with: rows[i].1) }
                    notes[i].stringValue = rows[i].2
                }
            }
            for i in rows.indices { (names[i].isHidden, notes[i].isHidden) = (controls[i].isHidden, controls[i].isHidden) }
            add.label = tr(type == .smc ? "add.add" : "add.next")
            add.setAccessibilityLabel(add.label)
            add.isEnabled = ready
            (add.needsDisplay, plate.needsDisplay) = (true, true)
            fit()
        }

        private func name(_ view: NSView) -> NSTextField { view as! NSTextField }

        func controlTextDidChange(_ notification: Notification) {
            board.name = name.stringValue
            add.isEnabled = ready
        }

        private var talls: [CGFloat] {
            zip(controls, notes).map { $0.isHidden ? 0 : 44 + ($1.stringValue.isEmpty ? 0 : $1.height(at: 270) + 2) }
        }
        private var form: CGFloat { max(talls.reduce(0, +), 176) }

        // As tall as the type's rows need. The sheet hangs from the window's top, so it grows downwards.
        private func fit() {
            let size = NSSize(width: 680, height: 316 + form)
            guard let window, window.contentView === self, window.frame.size != size else { return setFrameSize(size) }
            let frame = NSRect(x: window.frame.midX - size.width / 2, y: window.frame.maxY - size.height, width: size.width, height: size.height)
            window.setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            setFrameSize(size)
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            guard !controls.isEmpty else { return }
            title.set(24, 22, size.width - 48, 26)
            let w = (size.width - 48 - 24) / 3
            for (i, card) in cards.enumerated() { card.set(24 + (w + 12) * CGFloat(i), 64, w, 118) }
            about.set(26, 194, size.width - 52, 34)
            var y: CGFloat = 240
            for (i, tall) in talls.enumerated() {
                names[i].set(26, y + 7, 100, 18)
                controls[i].setFrameOrigin(NSPoint(x: 132, y: y + (32 - controls[i].frame.height) / 2))
                notes[i].set(134, y + 35, 270, tall - 40)
                y += tall
            }
            plate.set(size.width - 24 - 236, 240, 236, form - 12)
            let wide = max(add.intrinsicContentSize.width, 96), other = max(cancel.intrinsicContentSize.width, 96)
            add.set(size.width - 24 - wide, size.height - 56, wide, 32)
            cancel.set(add.frame.minX - 10 - other, size.height - 56, other, 32)
        }

        override func draw(_ dirty: NSRect) { fill(bounds, 0, UI.panel) }
    }

    // How many of a kind: less, the number, more. The number can be typed.
    final class CountStep: Flat, NSTextFieldDelegate {
        private var n: Int, set: (Int) -> Void
        private let less: Push, more: Push, number: NSTextField

        init(_ name: String, _ n: Int, _ set: @escaping (Int) -> Void = { _ in }) {
            (self.n, self.set) = (n, set)
            less = Push(symbol: "minus", name + " -1")
            more = Push(symbol: "plus", name + " +1")
            number = field("\(n)", 52)
            super.init(frame: NSRect(x: 0, y: 0, width: 132, height: 32))
            for (button, by) in [(less, -1), (more, 1)] {
                button.toolTip = nil
                button.run = { [weak self] in if let self { self.set(self.n + by) } }
                addSubview(button)
            }
            (less.isEnabled, more.isEnabled) = (n > 0, n < 64)
            number.alignment = .center
            number.font = UI.digits(UI.title, .semibold)
            (number.act, number.delegate) = (nil, self)
            number.setAccessibilityLabel(name)
            addSubview(number)
            less.set(0, 0, 32, 32)
            number.set(40, (32 - number.frame.height) / 2, 52, number.frame.height)
            more.set(100, 0, 32, 32)
        }

        required init?(coder: NSCoder) { nil }

        // Its parts act on it, so they stay and it takes the number.
        override func take(_ new: Flat) -> Bool {
            guard let new = new as? CountStep else { return false }
            (n, set) = (new.n, new.set)
            (less.isEnabled, more.isEnabled) = (n > 0, n < 64)
            if number.currentEditor() == nil || (Int(number.stringValue) ?? 0) != n && !number.stringValue.isEmpty { number.stringValue = "\(n)" }
            return true
        }

        func controlTextDidChange(_ notification: Notification) { set(min(max(Int(number.stringValue) ?? 0, 0), 64)) }
        func controlTextDidEndEditing(_ notification: Notification) { number.stringValue = "\(n)" }
    }

    // MARK: In the drawer's place

    // Calibration speaks from under the plate, and the plate shows which control it means.
    final class Guide: Flat {
        private let title: NSTextField, note: NSTextField
        private var done: Int, of: Int
        private var leading: [Push], trailing: [Push]

        init(_ title: String, _ note: String, warn: Bool = false, done: Int, of: Int, leading: [Push], trailing: [Push]) {
            self.title = text(title, UI.large, .semibold, UI.ink, lines: 2)
            self.note = text(note, UI.title, .regular, warn ? UI.warn : UI.ink2, lines: 2)
            (self.done, self.of, self.leading, self.trailing) = (done, of, leading, trailing)
            super.init(frame: .zero)
            ([self.title, self.note] as [NSView] + leading + trailing).forEach(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        // The user watches the board, so VoiceOver says each new step.
        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Guide else { return false }
            let said = [title.stringValue, note.stringValue]
            _ = patch(title, with: new.title)
            _ = patch(note, with: new.note)
            (done, of) = (new.done, new.of)
            patch(&leading, in: self, with: new.leading)
            patch(&trailing, in: self, with: new.trailing)
            if said != [title.stringValue, note.stringValue] {
                NSAccessibility.post(
                    element: NSApp as Any, notification: .announcementRequested,
                    userInfo: [.announcement: title.stringValue + " " + note.stringValue, .priority: NSAccessibilityPriorityLevel.high.rawValue])
            }
            return true
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            let w = size.width - 80
            let h = title.height(at: w)
            title.set(40, 58, w, h)
            note.set(40, 58 + h + 6, w, note.height(at: w))
            var x: CGFloat = 40
            for button in leading {
                button.set(x, size.height - 58, max(button.intrinsicContentSize.width, 96), 34)
                x = button.frame.maxX + 10
            }
            x = size.width - 40
            for button in trailing.reversed() {
                let width = max(button.intrinsicContentSize.width, 96)
                button.set(x - width, size.height - 58, width, 34)
                x -= width + 10
            }
        }

        override func draw(_ dirty: NSRect) {
            fill(bounds, 0, UI.panel)
            fill(NSRect(x: 0, y: 0, width: bounds.width, height: 1), 0, UI.line)
            // How far along: a bar with a part per control.
            guard of > 0 else { return }
            let gap: CGFloat = of > 24 ? 2 : 5, w = (bounds.width - 80 - gap * CGFloat(of - 1)) / CGFloat(of)
            for i in 0..<of { fill(NSRect(x: 40 + (w + gap) * CGFloat(i), y: 32, width: w, height: 6), 3, i < done ? UI.good : i == done ? UI.pick : UI.track) }
        }
    }

    // Arranging: the four arrows large, and the way out.
    final class ArrangeBar: Flat {
        private let title: NSTextField, note: NSTextField, done: Push
        private var arrows: [ArrowKey]

        init(_ name: String, can: Set<Board.Move>, _ move: @escaping (Board.Move) -> Void = { _ in }, _ done: @escaping () -> Void = {}) {
            title = text(tr("arrange.title", ["name": name]), UI.large, .semibold)
            note = text(tr("arrange.note"), UI.title, .regular, UI.ink2, lines: 2)
            self.done = push(tr("done"), .lead, done)
            arrows = [("arrow.up", "board.up", .up), ("arrow.left", "board.left", .left), ("arrow.down", "board.down", .down), ("arrow.right", "board.right", .right)].map {
                (symbol: String, key: String, way: Board.Move) in
                let arrow = ArrowKey(tr(key)) { move(way) }
                (arrow.symbolName, arrow.isEnabled) = (symbol, can.contains(way))
                return arrow
            }
            super.init(frame: .zero)
            ([title, note, self.done] + arrows).forEach(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? ArrangeBar else { return false }
            patch(&arrows, in: self, with: new.arrows)
            return patch(title, with: new.title) && patch(note, with: new.note) && patch(done, with: new.done)
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            title.set(40, 36, size.width - 360, 26)
            note.set(40, 70, size.width - 380, 44)
            done.set(40, size.height - 62, 120, 36)
            // As the keys sit on a keyboard.
            let key: CGFloat = 60, gap: CGFloat = 8, left = size.width - 40 - key * 3 - gap * 2, top = (size.height - key * 2 - gap) / 2
            arrows[0].set(left + key + gap, top, key, key)
            for (i, arrow) in arrows.dropFirst().enumerated() { arrow.set(left + (key + gap) * CGFloat(i), top + key + gap, key, key) }
        }

        override func draw(_ dirty: NSRect) {
            fill(bounds, 0, UI.panel)
            fill(NSRect(x: 0, y: 0, width: bounds.width, height: 1), 0, UI.line)
        }
    }

    final class ArrowKey: Press {
        var symbolName = ""
        override var ring: CGFloat { UI.r2 }
        override func draw(_ dirty: NSRect) {
            fill(bounds, UI.r2, over && isEnabled ? UI.tileOver : UI.tile)
            putSymbol(symbolName, 18, isEnabled ? UI.ink : UI.ink3.withAlphaComponent(0.5), at: NSPoint(x: bounds.midX, y: bounds.midY), .semibold)
        }
    }
#endif
