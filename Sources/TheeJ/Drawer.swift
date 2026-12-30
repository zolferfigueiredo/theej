#if canImport(AppKit)
    import AppKit

    // Something a control can do, as the library shows it.
    struct Item {
        enum Does: Equatable { case job(Target), action(String), otherApp }

        var does: Does
        var title: String
        var note = ""  // the device it reaches
        var icon: (CGFloat, NSPoint, NSColor) -> Void
        var on = false
    }

    private func symbolIcon(_ name: String) -> (CGFloat, NSPoint, NSColor) -> Void {
        { size, center, color in putSymbol(name, size * 0.8, color, at: center) }
    }

    private func section(_ title: String, _ items: [Item]) -> PickSection<Item> {
        PickSection(title: title, items: items.map { ($0.title, $0) })
    }

    // The device behind a job, or why it cannot reach it now.
    func jobNote(_ job: Target, _ live: Live) -> (String, warn: Bool) {
        guard live.away(job) else { return (live.devices[job] ?? "", false) }
        if case .app = job { return (tr("missing.app"), true) }
        return (tr("missing.screen"), true)
    }

    // What a knob or fader can set. apps are those to offer, nil where macOS is too old to set an app's volume.
    func jobSections(_ board: Board, _ control: Int, _ live: Live, apps: [String]?) -> [PickSection<Item>] {
        let picked = board.profile.jobs(of: control)
        func item(_ job: Target) -> Item { Item(does: .job(job), title: jobLabel(job), note: jobNote(job, live).0, icon: jobFace(job, live), on: picked.contains(job)) }
        // A screen the profile uses stays on offer while it is unplugged, and so does an app that is gone.
        let used = board.profile.jobs.joined().compactMap { job in if case .brightness(let n) = job { n + 1 } else if case .contrast(let n) = job { n + 1 } else { nil } }
        let external = Array(0..<max(live.screens, used.max() ?? 0))
        let gone = picked.compactMap { job in if case .app(let id) = job, apps?.contains(id) == false { id } else { nil } }
        return [
            section(tr("section.volume"), ([.master, .microphone, .systemSounds] + (apps == nil ? [] : [.focusedApp, .otherApps])).map(item))
        ]
            + (apps.map { apps in
                [section(tr("section.apps"), (gone + apps).map { item(.app($0)) } + [Item(does: .otherApp, title: tr("other"), icon: symbolIcon("ellipsis"))])]
            } ?? []) + [
                section(
                    tr("section.screens"),
                    ([.builtinBrightness] + external.map(Target.brightness) + [.builtinContrast] + external.map(Target.contrast) + [.nightShift, .zoom]).map(item)),
                section(tr("section.keyboard"), [.builtinKeyboard, .externalKeyboard].map(item)),
            ]
    }

    // What a button can do. Each kind of action that takes a setting is there once.
    func actionSections(_ board: Board, _ picked: [String]) -> [PickSection<Item>] {
        let kinds = Set(picked.map(actionKind))
        func item(_ action: String) -> Item {
            Item(
                does: .action(action), title: actionTitle(action, on: board),
                icon: { size, center, color in putImage(actionIcon(action, tint: color), size * 1.14, at: center) }, on: kinds.contains(actionKind(action)))
        }
        // Not on offer, but a button of an older setup can have them.
        let play = picked.filter { ["media.play", "media.pause"].contains($0) }
        let pots = board.controls.indices.filter { board.controls[$0].kind != .button }
        return [
            section(tr("action.group.media"), (["media.playpause"] + play + ["media.previous", "media.next", "volume.up", "volume.down", "mute.all"]).map(item)),
            section(tr("action.group.apps"), ["open:", "close:", "url:"].map(item)),
            section(tr("action.group.system"), ["mute.mic", "keys:", "nightlight", "screens.off", "pc.lock", "pc.sleep"].map(item)),
            section(
                tr("action.group.claude"),
                [
                    "allow", "always", "deny", "stop", "dictate", "new", "previous", "next", "changes", "files", "terminal", "browser",
                    "simulator", "sidechat", "mode", "model",
                ].map { item("claude.\($0)") }),
            section(
                appName,
                (["profile.previous", "profile.next"] + board.profiles.indices.map { "profile:\($0)" }
                    + ["settings", "lights.next", "lights.previous", "lights.on", "lights.off"]).map(item)),
            section(
                tr("action.group.fkeys"),
                functionKeys.map { key in
                    var item = item(key.action)
                    item.icon = symbolIcon("keyboard")
                    return item
                }),
            section(tr("action.group.mute"), pots.map { item("mute:\($0)") }),
        ].filter { !$0.items.isEmpty }
    }

    // One thing to add or take away. Large enough to hit without aiming, and it says it is on by more than colour.
    final class Tile: Press {
        private var item = Item(does: .otherApp, title: "", icon: { _, _, _ in })

        convenience init(_ item: Item, _ run: @escaping () -> Void = {}) {
            self.init(item.title, run)
            self.item = item
            toolTip = nil
            if item.does != .otherApp { setAccessibilityRole(.checkBox) }
            setAccessibilityLabel([item.title, item.note].filter { !$0.isEmpty }.joined(separator: ", "))
            setAccessibilityValue(item.does == .otherApp ? nil : item.on)
        }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? Tile else { return }
            item = new.item
            setAccessibilityRole(new.accessibilityRole())
        }

        override func draw(_ dirty: NSRect) {
            let r = bounds, ink = isEnabled ? UI.ink : UI.ink3
            fill(r, UI.r1, over && isEnabled ? UI.tileOver : UI.tile)
            if item.on {
                fill(r, UI.r1, UI.pickWash)
                edge(r, UI.r1, UI.pick, 1.5)
            }
            let center = NSPoint(x: 22, y: r.midY)
            item.icon(20, center, ink)
            if item.on {
                let at = NSPoint(x: center.x + 10, y: center.y + 10)
                fill(NSRect(x: at.x - 8, y: at.y - 8, width: 16, height: 16), 8, UI.panel)
                fill(NSRect(x: at.x - 6.5, y: at.y - 6.5, width: 13, height: 13), 6.5, UI.pick)
                putSymbol("checkmark", 7.5, .white, at: at, .black)
            }
            let words = NSRect(x: 42, y: 2, width: r.width - 48, height: r.height - 4)
            guard !item.note.isEmpty else {
                put(item.title, UI.font(UI.body, .medium), ink, words, lines: 3, middle: true)
                return
            }
            let h = measure(item.title, UI.font(UI.body, .medium), width: words.width, lines: 2).height, top = words.midY - (h + 13) / 2
            put(item.title, UI.font(UI.body, .medium), ink, NSRect(x: 42, y: top, width: words.width, height: h), lines: 2)
            put(item.note, UI.font(UI.small), UI.ink2, NSRect(x: 42, y: top + h - 1, width: words.width, height: 14))
        }
    }

    // Six dots: with others beside it, this row can be dragged above or below them, or moved with the up and down keys.
    final class Grip: Press {
        var step: ((Int) -> Void)?  // by one place, up being -1; nil where it is alone
        var drag: (_ by: CGFloat, _ done: Bool) -> Void = { _, _ in }
        private var from: CGFloat?

        override var acceptsFirstResponder: Bool { step != nil && super.acceptsFirstResponder }
        override func isAccessibilityElement() -> Bool { step != nil }

        override func draw(_ dirty: NSRect) {
            let ink = over && step != nil ? UI.ink : UI.ink3
            for column in 0..<2 {
                for row in 0..<3 { fill(NSRect(x: 7 + CGFloat(column) * 4, y: bounds.midY - 6 + CGFloat(row) * 5, width: 2, height: 2), 1, ink) }
            }
        }

        override func resetCursorRects() { if step != nil { addCursorRect(bounds, cursor: .openHand) } }

        override func mouseDown(with event: NSEvent) {
            guard step != nil else { return }
            window?.makeFirstResponder(self)
            from = event.locationInWindow.y
        }
        override func mouseDragged(with event: NSEvent) {
            guard let from else { return }
            NSCursor.closedHand.set()
            drag(from - event.locationInWindow.y, false)
        }
        override func mouseUp(with event: NSEvent) {
            guard let from else { return }
            self.from = nil
            drag(from - event.locationInWindow.y, true)
        }

        override func keyDown(with event: NSEvent) {
            guard let step, [125, 126].contains(event.keyCode) else { return super.keyDown(with: event) }
            step(event.keyCode == 126 ? -1 : 1)
        }
    }

    // One thing the control does now: what it is, which device it reaches, its setting, and a cross to take it away.
    final class Doing: Flat {
        var number: Int? { didSet { if number != oldValue { needsDisplay = true } } }
        let grip: Grip
        private var title: String, note: String, warn: Bool
        private var icon: (CGFloat, NSPoint, NSColor) -> Void
        private let extra: NSView?, cross: Cross

        init(
            _ title: String, note: String = "", warn: Bool = false, number: Int? = nil, extra: NSView? = nil, icon: @escaping (CGFloat, NSPoint, NSColor) -> Void,
            remove: @escaping () -> Void
        ) {
            (self.title, self.note, self.warn, self.number, self.extra, self.icon) = (title, note, warn, number, extra, icon)
            cross = Cross(tr("remove") + " " + title, remove)
            grip = Grip(title)
            grip.toolTip = nil
            super.init(frame: .zero)
            [grip, cross].forEach(addSubview)
            extra.map(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Doing else { return false }
            if let extra, let from = new.extra { guard patch(extra, with: from) else { return false } } else if extra != nil || new.extra != nil { return false }
            (title, note, warn, number, icon) = (new.title, new.note, new.warn, new.number, new.icon)
            return patch(cross, with: new.cross) && patch(grip, with: new.grip)
        }

        // What VoiceOver reads of the row, as the drawing says it.
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
        override func accessibilityLabel() -> String? { [title, note].filter { !$0.isEmpty }.joined(separator: ", ") }

        // Several actions run in this order, so each says which it is.
        private var left: CGFloat { number == nil ? 50 : 66 }
        private func words(_ width: CGFloat) -> CGFloat { measure(title, UI.font(UI.body, .medium), width: width - left - 36, lines: 2).height }
        private func head(_ width: CGFloat) -> CGFloat { max(48, words(width) + (note.isEmpty ? 0 : 15) + 16) }
        func tall(_ width: CGFloat) -> CGFloat { head(width) + (extra.map { $0.frame.height + 10 } ?? 0) }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            let top = head(size.width)
            cross.set(size.width - 34, (top - 28) / 2, 28, 28)
            grip.set(0, (top - 32) / 2, 18, 32)
            extra?.setFrameOrigin(NSPoint(x: left - 2, y: top - 4))
        }

        override func draw(_ dirty: NSRect) {
            let top = head(bounds.width)
            fill(bounds, UI.r1, UI.tile)
            if let number { put("\(number)", UI.digits(UI.body, .semibold), UI.ink2, NSRect(x: 18, y: 0, width: 14, height: top), .center, middle: true) }
            icon(22, NSPoint(x: left - 18, y: top / 2), UI.ink)
            let h = words(bounds.width), y = (top - h - (note.isEmpty ? 0 : 15)) / 2
            put(title, UI.font(UI.body, .medium), UI.ink, NSRect(x: left, y: y, width: bounds.width - left - 36, height: h), lines: 2)
            if !note.isEmpty { put(note, UI.font(UI.small), warn ? UI.warn : UI.ink2, NSRect(x: left, y: y + h, width: bounds.width - left - 36, height: 15)) }
        }
    }

    // Under the plate: on the left what the picked control does now, on the right everything it could do.
    final class Drawer: Flat, NSSearchFieldDelegate {
        struct Does {
            var pick: (Item.Does) -> Void = { _ in }  // a tile, to add what it stands for or take it away
            var remove: (Int) -> Void = { _ in }, move: (Int, Int) -> Void = { _, _ in }  // rows by their place
            var set: (Int, String) -> Void = { _, _ in }, record: (Int) -> Void = { _ in }, choose: (Int) -> Void = { _ in }
            var clear = {}
        }

        private var does: Does
        private var of: String  // the control it is for: another one starts without a search, on the group of what it does
        private var library: [PickSection<Item>]
        private var group: Int, query: String
        private var idle: Bool  // a MIDI board's button that calibration has not found has nothing to keep its actions by
        private let title: NSTextField, level: NSTextField, clear: Push
        private var rows: [Doing]
        private var words: String  // under the rows
        private let hint: NSTextField, nothing = text(tr("picks.none"), UI.body, .regular, UI.ink2)
        private let list = NSScrollView(), stack = Flat()
        private var tabs: Tabs, tiles: [Tile] = []
        private let search = NSSearchField(), scroll = NSScrollView(), grid = Flat()
        private var lifted: (row: Int, by: CGFloat, to: Int)?
        static let left: CGFloat = 288

        init(_ board: Board, _ live: Live, _ control: Int, apps: [String]?, group: Int? = nil, listening: Bool = false, _ does: Does = Does()) {
            let f = face(board, control, live)
            var rows: [Doing] = []
            if f.isButton {
                let actions = board.buttonKey(control).flatMap { board.profile.buttons[$0] } ?? []
                library = actionSections(board, actions)
                for (i, action) in actions.enumerated() {
                    rows.append(
                        Doing(
                            actionTitle(action, on: board), number: actions.count > 1 ? i + 1 : nil,
                            extra: Drawer.setting(action, i, listening: listening, does), icon: actionFace(action), remove: { does.remove(i) }))
                }
                words = actions.isEmpty ? tr("button.empty") : actions.count > 1 ? tr("button.several") : ""
            } else {
                let jobs = board.profile.jobs(of: control)
                library = jobSections(board, control, live, apps: apps)
                for (i, job) in jobs.enumerated() {
                    var (note, warn) = jobNote(job, live)
                    if !warn, live.blockedApps, job.capturesSound { (note, warn) = (tr("needs_permission"), true) }
                    rows.append(Doing(jobLabel(job), note: note, warn: warn, icon: jobFace(job, live), remove: { does.remove(i) }))
                }
                words = jobs.isEmpty ? tr("knob.empty") : jobs.count > 1 ? tr("knob.several") : ""
            }
            title = text(f.name, UI.title, .semibold)
            level = text("", UI.title, .semibold)
            clear = Push(tr("clear"), .bare, does.clear)
            clear.isEnabled = !rows.isEmpty
            hint = text("", rows.isEmpty ? UI.body : UI.small, .regular, UI.ink2, lines: 3)
            (self.rows, self.does, query) = (rows, does, "")
            idle = f.isButton && board.buttonKey(control) == nil
            of = "\(board.id) \(board.active) \(control)"
            self.group = group ?? library.firstIndex { $0.items.contains(where: \.item.on) } ?? 0
            tabs = Tabs([])
            super.init(frame: .zero)
            search.placeholderString = tr("picks.search")
            search.setAccessibilityLabel(tr("picks.search"))
            search.controlSize = .large
            search.delegate = self
            search.act = Act { [weak self] _ in self?.searched() }
            for (view, content) in [(list, stack), (scroll, grid)] {
                view.drawsBackground = false
                view.hasVerticalScroller = true
                view.scrollerStyle = .overlay
                view.autohidesScrollers = true
                view.documentView = content
                addSubview(view)
            }
            (rows + [hint]).forEach(stack.addSubview)
            [title, level, clear, tabs, search, nothing].forEach(addSubview)
            show(f)
            wire()
            fillLibrary()
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Drawer else { return false }
            if of != new.of {
                (of, group, query) = (new.of, new.group, new.query)
                search.abortEditing()
                search.stringValue = query
                for view in [list, scroll] { view.contentView.scroll(to: .zero) }
            }
            (library, does, lifted, idle, words) = (new.library, new.does, nil, new.idle, new.words)
            group = min(group, library.count - 1)
            patch(&rows, in: stack, with: new.rows)
            for (old, new) in [(title, new.title), (level, new.level), (clear, new.clear), (hint, new.hint)] as [(NSView, NSView)] { _ = patch(old, with: new) }
            wire()
            fillLibrary()
            return true
        }

        // Its level and mute follow the board.
        func show(_ f: Face) {
            let (state, color): (String, NSColor) =
                f.lost
                ? (tr("needs_calibration"), UI.warn)
                : f.muted ? (tr("muted"), UI.muted) : f.isButton ? ("", UI.ink) : f.level == nil ? (tr("unread"), UI.ink2) : (f.percent, UI.ink2)
            if level.stringValue != state { level.stringValue = state }
            level.textColor = color
            level.font = UI.digits(UI.title, f.level == nil && !f.lost ? .regular : .semibold)
            let under = f.muted && !rows.isEmpty ? tr("knob.muted") : words
            guard hint.stringValue != under else { return }
            hint.stringValue = under
            placeRows()
        }

        // What sets the part of an action after its colon: an address, keys or an app. The iOS Simulator has how to give the Claude
        // app its keys, as they do nothing until then.
        private static func setting(_ action: String, _ row: Int, listening: Bool, _ does: Does) -> NSView? {
            let kind = actionKind(action), setting = String(action.dropFirst(kind.count))
            switch kind {
            case "url:":
                let address = field(setting, 214, hint: "https://") { does.set(row, "url:" + $0.trimmingCharacters(in: .whitespaces)) }
                address.setAccessibilityLabel(tr("action.open_url"))
                return address
            case "keys:":
                return Keys(listening ? .listening : pressedKeys(action).map { .set($0.label) } ?? .empty, width: 214, remove: { does.set(row, "keys:") }) {
                    does.record(row)
                }
            case "open:", "close:": return push(setting.isEmpty ? tr("choose") : appName(setting), symbol: "folder") { does.choose(row) }
            case "claude.simulator":
                let note = text(tr("action.claude_simulator_setup", ["keys": claudeKeys(action)?.label ?? ""]), UI.small, .regular, UI.ink2, lines: 5)
                note.frame.size = NSSize(width: 214, height: note.height(at: 214))
                return note
            default: return nil
            }
        }

        // MARK: The rows' order

        private func wire() {
            for (i, row) in rows.enumerated() {
                let grip = row.grip
                grip.step = rows.count < 2 ? nil : { [weak self] in self?.move(i, to: i + $0) }
                grip.drag = { [weak self] by, done in self?.drag(i, by, done) }
                grip.setAccessibilityCustomActions(
                    [("board.up", -1), ("board.down", 1)].filter { rows.indices.contains(i + $0.1) }.map { key, step in
                        NSAccessibilityCustomAction(name: tr(key)) { [weak self] in
                            self?.move(i, to: i + step)
                            return true
                        }
                    })
            }
        }

        private func move(_ row: Int, to: Int) {
            guard rows.indices.contains(to), row != to else { return }
            does.move(row, to)
            window?.makeFirstResponder(rows[to].grip)
        }

        // The others make room as it passes them.
        private func drag(_ row: Int, _ by: CGFloat, _ done: Bool) {
            if lifted == nil { stack.addSubview(rows[row]) }
            lifted = (row, by, lifted?.to ?? row)
            placeRows()
            guard done, let to = lifted?.to else { return }
            lifted = nil
            placeRows()
            move(row, to: to)
        }

        private func placeRows() {
            let talls = rows.map { $0.tall(Drawer.left) }
            var order = Array(rows.indices)
            var above: CGFloat = 0
            if let lifted {
                above = talls[..<lifted.row].reduce(0) { $0 + $1 + 6 } + lifted.by
                let middle = above + talls[lifted.row] / 2
                order.remove(at: lifted.row)
                var y: CGFloat = 0
                let to = order.prefix { row in
                    y += talls[row] + 6
                    return y - 6 - talls[row] / 2 < middle
                }.count
                order.insert(lifted.row, at: to)
                self.lifted?.to = to
            }
            var y: CGFloat = 0
            for (place, row) in order.enumerated() {
                rows[row].set(0, row == lifted?.row ? above : y, Drawer.left, talls[row])
                if rows[row].number != nil { rows[row].number = place + 1 }
                y += talls[row] + 6
            }
            let height = hint.stringValue.isEmpty ? 0 : hint.height(at: Drawer.left - 4)
            hint.set(0, y + (rows.isEmpty ? 0 : 2), Drawer.left - 4, height)
            if height > 0 { y += height + 14 }
            stack.frame = NSRect(x: 0, y: 0, width: Drawer.left, height: max(y, list.frame.height))
        }

        // MARK: The library

        func controlTextDidChange(_ notification: Notification) { searched() }

        private func searched() {
            guard query != search.stringValue else { return }
            query = search.stringValue
            fillLibrary()
            scroll.contentView.scroll(to: .zero)
        }

        private func open(_ index: Int) {
            (group, query) = (index, "")
            search.stringValue = ""
            fillLibrary()
            scroll.contentView.scroll(to: .zero)
        }

        private func fillLibrary() {
            let hits = found(library, query)
            let items = hits.map { $0.flatMap(\.items) } ?? library[group].items
            let counts = library.map { $0.items.filter(\.item.on).count }
            _ = patch(tabs, with: Tabs(library.map(\.title), selected: hits == nil ? group : -1, counts: hits == nil ? counts : []) { [weak self] in self?.open($0) })
            let pick = does.pick
            let idle = idle
            patch(
                &tiles, in: grid,
                with: items.map { item in
                    let tile = Tile(item.item) { pick(item.item.does) }
                    tile.isEnabled = !idle
                    return tile
                })
            nothing.isHidden = !tiles.isEmpty
            noted = items.contains { !$0.item.note.isEmpty }
            setFrameSize(frame.size)
        }

        private var noted = false

        override func draw(_ dirty: NSRect) {
            fill(bounds, 0, UI.panel)
            fill(NSRect(x: 0, y: 0, width: bounds.width, height: 1), 0, UI.line)
            fill(NSRect(x: 24 + Drawer.left + 20, y: 20, width: 1, height: bounds.height - 40), 0, UI.line)
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            let left = Drawer.left, x: CGFloat = 24
            let clearW = clear.intrinsicContentSize.width
            clear.set(x + left - clearW + 8, 15, clearW, 32)
            let titleW = min(title.fittingSize.width, left - clearW - 40)
            title.set(x - 2, 21, titleW, 20)
            level.set(x + titleW + 6, 21, left - clearW - titleW - 6, 20)
            list.frame = NSRect(x: x, y: 58, width: left, height: max(size.height - 58, 0))
            placeRows()
            let right = x + left + 41, room = max(size.width - right - 24, 0)
            // Long languages first give up room inside the tabs, then the search field.
            tabs.pad = 14
            if tabs.intrinsicContentSize.width + 16 + 110 > room { tabs.pad = 9 }
            let tabsW = min(tabs.intrinsicContentSize.width, room)
            tabs.set(right - (tabs.selected == 0 ? 0 : tabs.pad), 15, tabsW, 32)
            let searchW = min(room - tabsW - 16, 190)
            search.set(right + room - searchW, 16, max(searchW, 0), 30)
            scroll.frame = NSRect(x: right, y: 58, width: room, height: max(size.height - 58, 0))
            let columns = max(Int((room + 8) / (noted ? 208 : 168)), 2)
            let w = (room - 8 * CGFloat(columns - 1)) / CGFloat(columns), h: CGFloat = 52
            for (i, tile) in tiles.enumerated() { tile.set(CGFloat(i % columns) * (w + 8), CGFloat(i / columns) * (h + 8), w, h) }
            grid.frame = NSRect(x: 0, y: 0, width: room, height: max(CGFloat((tiles.count + columns - 1) / columns) * (h + 8) + 12, scroll.frame.height))
            nothing.set(right, 66, room, 20)
        }
    }

    // Nothing picked: what to do, in the words the app has for it.
    func pickHint(_ board: Board) -> Box {
        let words = text(
            board.controls.isEmpty ? tr("board.empty") : tr(board.type == .smc ? "smc.hint" : "board.hint"), UI.large, .regular, UI.ink2, lines: 3, align: .center)
        let box = Box(UI.panel, [words]) { size in
            let w = min(size.width - 80, 560), h = words.height(at: w)
            words.set((size.width - w) / 2, (size.height - h) / 2, w, h)
        }
        box.topLine = true
        return box
    }
#endif
