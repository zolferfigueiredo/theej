#if canImport(AppKit)
    import AppKit

    // The sidebar: the open board's profiles, then the app's own pages. It is wide or thin, never gone, and everything in it
    // keeps its place at both widths. It starts under the window's three buttons.
    final class Side: Flat {
        struct Does {
            var profile: (Int) -> Void = { _ in }, edit: (Int) -> Void = { _ in }
            var add = {}, general = {}, about = {}
        }

        static let gap: CGFloat = 20  // outside it: to the window's edge, and to the board
        static let wide: CGFloat = gap + 224, thin: CGFloat = gap + 60
        // How much of the bottom the board's lower panel takes. It runs on under the sidebar, so both sides of it look the same.
        var shelf: CGFloat = 0 { didSet { if shelf != oldValue { needsDisplay = true } } }
        private let list: ProfileList, general: SideRow, about: SideRow

        // Without a board there are no profiles.
        init(_ board: Board?, page: Page, thin: Bool, update: Bool, quiet: Bool, _ does: Does = Does()) {
            list = ProfileList(board, thin: thin, open: ![.general, .about].contains(page), does)
            list.isHidden = board == nil
            general = SideRow("gearshape", tr("tab.general"), on: page == .general, thin: thin, does.general)
            about = SideRow("info.circle", tr("tab.about"), on: page == .about, thin: thin, badge: update, does.about)
            super.init(frame: .zero)
            [list, general, about].forEach(addSubview)
            guard quiet else { return }
            // Calibration comes first, and ends with Finish or Cancel.
            for row in [general, about] { (row.alphaValue, row.isEnabled) = (0.35, false) }
            list.isEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Side else { return false }
            for (old, new) in [(list, new.list), (general, new.general), (about, new.about)] as [(NSView, NSView)] {
                old.alphaValue = new.alphaValue
                _ = patch(old, with: new)
            }
            return true
        }

        func row(_ profile: Int) -> NSView? { list.row(profile) }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            let x = Side.gap + 10, w = size.width - Side.gap - 20
            let top = Head.height + 10, bottom = size.height - Side.gap - 10
            list.set(x, top, w, bottom - 86 - top)
            general.set(x, bottom - 74, w, 36)
            about.set(x, bottom - 36, w, 36)
        }

        // A panel inset from the window's edge, as macOS 26 and later float a sidebar.
        override func draw(_ dirty: NSRect) {
            if shelf > 0 {
                fill(NSRect(x: 0, y: bounds.height - shelf, width: bounds.width, height: shelf), 0, UI.panel)
                fill(NSRect(x: 0, y: bounds.height - shelf, width: bounds.width, height: 1), 0, UI.line)
            }
            let panel = NSRect(x: Side.gap, y: Head.height, width: bounds.width - Side.gap, height: bounds.height - Head.height - Side.gap)
            fill(panel, 18, UI.side)
            edge(panel, 18, UI.line)
        }
    }

    // General or About: an icon and its word, or the icon alone. The open one is filled, as an open board is.
    final class SideRow: Press {
        private var symbolName = "", words = "", on = false, thin = false, badge = false
        override var ring: CGFloat { UI.r2 }

        convenience init(_ symbolName: String, _ words: String, on: Bool, thin: Bool, badge: Bool = false, _ run: @escaping () -> Void = {}) {
            self.init(words, run)
            (self.symbolName, self.words, self.on, self.thin, self.badge) = (symbolName, words, on, thin, badge)
            if !thin { toolTip = nil }
            setAccessibilityRole(.radioButton)
            setAccessibilityValue(on)
            if badge { setAccessibilityLabel(words + ", " + tr("update_available")) }
        }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? SideRow else { return }
            (symbolName, words, on, thin, badge) = (new.symbolName, new.words, new.on, new.thin, new.badge)
        }

        override func draw(_ dirty: NSRect) {
            let r = bounds, x = thin ? r.midX : 24
            fill(r, UI.r2, on ? UI.ink : UI.ink.withAlphaComponent(over ? 0.06 : 0))
            putSymbol(symbolName, thin ? 17 : UI.title, on ? UI.window : thin ? UI.ink : UI.ink2, at: NSPoint(x: x, y: r.midY))
            if !thin { put(words, UI.font(UI.body, .medium), on ? UI.window : UI.ink, NSRect(x: 44, y: 0, width: r.width - 52, height: r.height), middle: true) }
            // An update waits in About.
            if badge { fill(NSRect(x: thin ? x + 9 : r.maxX - 20, y: thin ? r.midY - 13 : r.midY - 4, width: 8, height: 8), 4, UI.pick) }
        }
    }

    // The profiles of a board. Click one to use it. The one in use opens its name, shortcut, export and removal; a right
    // click opens those of any, without using it.
    final class ProfileList: Flat {
        private var rows: [ProfileRow], thin: Bool
        private let add: Push, scroll = NSScrollView(), stack = Flat(), above = Fade(-90), below = Fade(90)
        private var followed: Int?  // the profile last scrolled to
        var isEnabled = true {
            didSet {
                (rows + [add]).forEach { $0.isEnabled = isEnabled }
                scroll.alphaValue = isEnabled ? 1 : 0.35
            }
        }
        private static let step = ProfileRow.tall + 6
        private var all: CGFloat { CGFloat(rows.count) * ProfileList.step - 6 }

        init(_ board: Board?, thin: Bool, open: Bool, _ does: Side.Does) {
            let letters = initials((board?.profiles ?? []).map(\.name))
            rows = (board?.profiles ?? []).enumerated().map { i, profile in
                let on = i == board?.active
                let row = ProfileRow(profile.name) { on && open ? does.edit(i) : does.profile(i) }
                row.more = { does.edit(i) }
                (row.name, row.keys, row.letters, row.on, row.open) = (profile.name, profile.shortcut?.label ?? "", thin ? letters[i] : "", on, open)
                row.toolTip = [row.name, row.keys].filter { !$0.isEmpty }.joined(separator: "\n")
                row.setAccessibilityRole(.radioButton)
                row.setAccessibilityValue(row.on)
                return row
            }
            add = Push(symbol: "plus", tr("add_profile"), .bare, does.add)
            (add.label, add.size) = thin ? ("", 17) : (tr("add_profile"), UI.body)
            if !thin { add.toolTip = nil }
            self.thin = thin
            super.init(frame: .zero)
            stack.setAccessibilityRole(.radioGroup)
            stack.setAccessibilityLabel(tr("profiles"))
            rows.forEach(stack.addSubview)
            scroll.drawsBackground = false
            scroll.documentView = stack
            addSubview(scroll)
            [above, below].forEach(addSubview)
            scroll.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
            addSubview(add)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? ProfileList else { return false }
            thin = new.thin
            patch(&rows, in: stack, with: new.rows)
            isEnabled = new.isEnabled
            return patch(add, with: new.add)
        }

        func row(_ profile: Int) -> NSView? { rows.indices.contains(profile) ? rows[profile] : nil }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            stack.frame = NSRect(x: 0, y: 0, width: size.width, height: all)
            let step = ProfileList.step
            for (i, row) in rows.enumerated() { row.set(0, step * CGFloat(i), size.width, ProfileRow.tall) }
            // Where there is more of it, the list ends inside a row.
            let room = size.height - 42
            scroll.frame = NSRect(x: 0, y: 0, width: size.width, height: all <= room ? all : ((room - 26) / step).rounded(.down) * step + 26)
            above.set(0, 0, size.width, 28)
            below.set(0, scroll.frame.maxY - 28, size.width, 28)
            if let on = rows.firstIndex(where: \.on), on != followed, size.height > 0 {
                stack.scrollToVisible(rows[on].frame.insetBy(dx: 0, dy: -28))  // clear of the fades
                followed = on
            }
            scrolled()
            let w = thin ? 36 : add.intrinsicContentSize.width
            add.set(thin ? (size.width - w) / 2 : 2, scroll.frame.maxY + 10, w, thin ? 36 : 32)
        }

        // The list fades out where there is more of it.
        @objc private func scrolled() {
            let shown = scroll.contentView.bounds
            (above.isHidden, below.isHidden) = (shown.minY < 1, shown.maxY > all - 1)
        }
    }

    // Over an end of the list. Clicks and scrolling go through it.
    private final class Fade: Flat {
        private var angle: CGFloat = 0
        convenience init(_ angle: CGFloat) {
            self.init(frame: .zero)
            self.angle = angle
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func draw(_ dirty: NSRect) { NSGradient(starting: UI.side.withAlphaComponent(0), ending: UI.side)!.draw(in: bounds, angle: angle) }
    }

    // A profile: its name and shortcut, or its letter while the sidebar is thin. The one in use is filled, and only outlined
    // while General or About is open instead of its board.
    final class ProfileRow: Press {
        static let tall: CGFloat = 40  // as wide as it is while the sidebar is thin
        var name = "", keys = "", letters = "", on = false, open = true
        override var ring: CGFloat { UI.r2 }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? ProfileRow else { return }
            (name, keys, letters, on, open) = (new.name, new.keys, new.letters, new.on, new.open)
        }

        override func draw(_ dirty: NSRect) {
            let r = bounds, lit = on && open, ink = lit ? UI.window : UI.ink
            fill(r, UI.r2, lit ? UI.ink : UI.ink.withAlphaComponent(over ? 0.12 : 0.06))
            if on, !open { edge(r, UI.r2, UI.ink2, 2) }
            guard letters.isEmpty else {
                put(letters, UI.font(UI.title, .semibold), ink, r, .center, middle: true)
                return
            }
            let two = !keys.isEmpty
            put(name, UI.font(UI.body, .semibold), ink, NSRect(x: 14, y: two ? 4 : 0, width: r.width - (lit ? 50 : 24), height: two ? 17 : r.height), middle: !two)
            if two { put(keys, UI.font(UI.small, .medium), lit ? UI.window.withAlphaComponent(0.66) : UI.ink2, NSRect(x: 14, y: 21, width: r.width - 24, height: 15)) }
            // The profile in use can be edited from here.
            if lit { putSymbol("pencil", 16, UI.window.withAlphaComponent(0.8), at: NSPoint(x: r.maxX - 22, y: r.midY), .bold) }
        }
    }
#endif
