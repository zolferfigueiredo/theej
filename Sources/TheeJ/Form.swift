#if canImport(AppKit)
    import AppKit

    // Settings: titled groups of rows, a name at the left and its control at the right.
    struct Row {
        var title: String
        var note = ""
        var warn = false
        var control: NSView?
        var below: NSView?  // a control too wide for the right side
    }

    final class Group: Flat {
        private let title: NSTextField, about: NSTextField
        private let card = Box(UI.panel, radius: UI.r2, border: UI.line)
        private var parts: [(name: NSTextField, note: NSTextField, control: NSView?, below: NSView?)] = []

        // The note is about every row. One about a single row goes in it.
        init(_ title: String, note: String = "", _ rows: [Row]) {
            self.title = text(title, UI.title, .semibold)
            about = text(note, UI.small, .regular, UI.ink2, lines: 4)
            super.init(frame: .zero)
            addSubview(self.title)
            addSubview(about)
            addSubview(card)
            for row in rows {
                let name = text(row.title, UI.body, .medium, UI.ink, lines: 2)
                let note = text(row.note, UI.small, .regular, row.warn ? UI.warn : UI.ink2, lines: 4)
                ([name, note, row.control, row.below] as [NSView?]).compactMap { $0 }.forEach(card.addSubview)
                row.control.map { tell($0, row.title) }
                parts.append((name, note, row.control, row.below))
            }
        }

        required init?(coder: NSCoder) { nil }

        // VoiceOver reads the row's name with the control at its other end.
        private func tell(_ view: NSView, _ name: String) {
            if view is NSSwitch || view is NSPopUpButton || view is Keys || (view as? NSTextField)?.isEditable == true {
                (view as? NSControl)?.setAccessibilityLabel(name)
            }
            view.subviews.forEach { tell($0, name) }
        }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Group, parts.count == new.parts.count else { return false }
            return patch(title, with: new.title) && patch(about, with: new.about)
                && zip(parts, new.parts).allSatisfy { old, new in
                    func same(_ old: NSView?, _ new: NSView?) -> Bool {
                        guard let old, let new else { return old == nil && new == nil }
                        return patch(old, with: new)
                    }
                    return patch(old.name, with: new.name) && patch(old.note, with: new.note) && same(old.control, new.control) && same(old.below, new.below)
                }
        }

        // Places the rows for this width and says how tall the group came out.
        @discardableResult
        func layout(width: CGFloat) -> CGFloat {
            title.set(2, 0, width - 4, 20)
            let aboutH = about.stringValue.isEmpty ? 0 : about.height(at: width - 4)
            about.set(2, 23, width - 4, aboutH)
            let head = aboutH > 0 ? 23 + aboutH + 10 : 30
            var y: CGFloat = 0
            var lines: [CGFloat] = []
            for (i, (name, note, control, below)) in parts.enumerated() {
                if i > 0 { lines.append(y) }
                let size = control?.frame.size ?? .zero
                let room = width - 32 - (size.width > 0 ? size.width + 16 : 0)
                let nameH = name.height(at: room), noteH = note.stringValue.isEmpty ? 0 : note.height(at: room) + 3
                let height = max(nameH + noteH + 24, 52)
                let top = y + (height - nameH - noteH) / 2
                name.set(16, top, room, nameH)
                note.set(16, top + nameH + 3, room, noteH)
                control?.set(width - 16 - size.width, y + (height - size.height) / 2, size.width, size.height)
                y += height
                if let below {
                    let tall = below.frame.height
                    below.set(16, y - 4, width - 32, tall)
                    y += tall + 12
                }
            }
            card.paint = { r in for line in lines { fill(NSRect(x: 16, y: line, width: r.width - 32, height: 1), 0, UI.line) } }
            card.set(0, head, width, y)
            return y + head
        }
    }

    // Groups in one or two columns, never wider than reads well. It scrolls where a short window or a long language needs it.
    final class Form: Flat {
        private let columns: [[Group]], scroll = NSScrollView(), page = Flat()

        init(_ columns: [[Group]]) {
            self.columns = columns
            super.init(frame: .zero)
            columns.joined().forEach(page.addSubview)
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.documentView = page
            addSubview(scroll)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Form, columns.map(\.count) == new.columns.map(\.count) else { return false }
            return zip(columns.joined(), new.columns.joined()).allSatisfy { patch($0, with: $1) }
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            scroll.frame = bounds
            // The preview's page at its top left; a scroller that takes room of its own leaves the columns that much less.
            let room = scroll.contentSize.width, gap: CGFloat = 28
            let width = min((room - 40 - gap * CGFloat(columns.count - 1)) / CGFloat(columns.count), 620)
            let left = columns.count == 1 ? (room - width) / 2 : 20
            var tallest: CGFloat = 0
            for (i, column) in columns.enumerated() {
                var y: CGFloat = 12
                for group in column {
                    let height = group.layout(width: width)
                    group.set(left + (width + gap) * CGFloat(i), y, width, height)
                    y += height + 26
                }
                tallest = max(tallest, y)
            }
            page.setFrameSize(NSSize(width: room, height: max(tallest, size.height)))
        }
    }

    // MARK: Controls, all the system's own

    // What is typed counts as the field is left, by Return, Tab or a click elsewhere.
    func field(_ value: String, _ width: CGFloat, hint: String = "", _ done: @escaping (String) -> Void = { _ in }) -> NSTextField {
        let field = NSTextField(string: value)
        field.placeholderString = hint
        field.controlSize = .large
        field.font = UI.font(UI.body)
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.sendsActionOnEndEditing = true
        field.act = Act { done(($0 as? NSTextField)?.stringValue ?? "") }
        field.frame = NSRect(x: 0, y: 0, width: width, height: field.intrinsicContentSize.height)
        return field
    }

    func popup(_ titles: [String], _ selected: Int = 0, _ width: CGFloat, _ pick: @escaping (Int) -> Void = { _ in }) -> NSPopUpButton {
        let popup = NSPopUpButton()
        titles.forEach { popup.menu?.addItem(withTitle: $0, action: nil, keyEquivalent: "") }
        popup.selectItem(at: selected)
        popup.controlSize = .large
        popup.font = UI.font(UI.body)
        popup.act = Act { pick(($0 as? NSPopUpButton)?.indexOfSelectedItem ?? 0) }
        popup.frame = NSRect(x: 0, y: 0, width: width, height: 30)
        return popup
    }

    func toggle(_ on: Bool, enabled: Bool = true, _ flip: @escaping (Bool) -> Void = { _ in }) -> NSSwitch {
        let toggle = NSSwitch()
        toggle.state = on ? .on : .off
        toggle.isEnabled = enabled
        toggle.act = Act { flip(($0 as? NSSwitch)?.state == .on) }
        toggle.frame.size = toggle.fittingSize
        return toggle
    }

    func systemPush(_ label: String, lead: Bool = false, enabled: Bool = true, _ run: @escaping () -> Void) -> NSButton {
        let push = NSButton(title: label, target: nil, action: nil)
        push.act = Act { _ in run() }
        push.isEnabled = enabled
        if lead { push.bezelColor = .controlAccentColor }
        push.frame.size = push.fittingSize
        return push
    }

    func push(_ label: String, _ kind: Push.Kind = .plain, symbol: String? = nil, enabled: Bool = true, _ run: @escaping () -> Void = {}) -> Push {
        let push = Push(label, kind, symbol: symbol, run)
        push.isEnabled = enabled
        push.frame.size = push.intrinsicContentSize
        return push
    }

    func iconPush(_ name: String, _ words: String, _ run: @escaping () -> Void = {}) -> Push {
        let push = Push(symbol: name, words, .plain, run)
        push.frame.size = NSSize(width: 32, height: 32)
        return push
    }

    // Views side by side, on their middles.
    final class Beside: Flat {
        private let views: [NSView], gap: CGFloat

        init(_ views: [NSView], gap: CGFloat = 8) {
            (self.views, self.gap) = (views, gap)
            super.init(frame: .zero)
            views.forEach(addSubview)
            place()
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Beside, views.count == new.views.count, zip(views, new.views).allSatisfy({ patch($0, with: $1) }) else { return false }
            place()
            return true
        }

        private func place() {
            let height = views.map(\.frame.height).max() ?? 0
            var x: CGFloat = 0
            for view in views {
                view.setFrameOrigin(NSPoint(x: x, y: ((height - view.frame.height) / 2).rounded()))
                x += view.frame.width + gap
            }
            frame.size = NSSize(width: x - gap, height: height)
        }
    }

    func label(_ string: String, _ size: CGFloat = UI.body, _ weight: NSFont.Weight = .regular, _ color: NSColor = UI.ink) -> NSTextField {
        let label = text(string, size, weight, color)
        label.sizeToFit()
        return label
    }

    // What a state is, in a word with its colour's dot.
    func status(_ words: String, _ color: NSColor) -> NSView {
        let dot = Box(color, radius: 4)
        dot.frame.size = NSSize(width: 8, height: 8)
        return Beside([dot, label(words, UI.body, .medium)], gap: 7)
    }

    // A shortcut: its keys, or a word that says what a click does. While it listens it carries the one line round it.
    final class Keys: Press {
        enum Shown: Equatable { case empty, listening, set(String) }
        private var shown = Shown.empty, refused = false
        private let cross = Cross(tr("remove_shortcut"))

        convenience init(_ shown: Shown, refused: Bool = false, width: CGFloat = 176, remove: @escaping () -> Void = {}, _ run: @escaping () -> Void = {}) {
            self.init(tr("shortcut"), run)
            (self.shown, self.refused) = (shown, refused)
            toolTip = tr("shortcut_tip")
            cross.run = remove
            addSubview(cross)
            frame = NSRect(x: 0, y: 0, width: width, height: 32)
            tell()
        }

        private func tell() {
            if case .set = shown { cross.isHidden = false } else { cross.isHidden = true }
            setAccessibilityValue(words)
        }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? Keys else { return }
            (shown, refused, cross.run) = (new.shown, new.refused, new.cross.run)
            tell()
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            cross.set(size.width - 30, 2, 28, 28)
        }

        private var words: String {
            switch shown {
            case .set(let keys): keys
            case .empty: tr("record_shortcut")
            case .listening: tr("press_shortcut")
            }
        }

        override func draw(_ dirty: NSRect) {
            fill(bounds, UI.r1, UI.field)
            if shown == .listening { edge(bounds, UI.r1, refused ? UI.warn : UI.pick, 2) } else { edge(bounds, UI.r1, UI.line) }
            let set = !cross.isHidden
            put(
                words, UI.font(set ? UI.title : UI.body, .medium), shown == .empty ? UI.ink2 : UI.ink,
                NSRect(x: 12, y: 0, width: bounds.width - (set ? 44 : 20), height: bounds.height), middle: true)
        }
    }

    final class Cross: Press {
        override var ring: CGFloat { 14 }
        override func draw(_ dirty: NSRect) {
            if over { fill(bounds, 14, UI.tileOver) }
            putSymbol("xmark", 10, over ? UI.ink : UI.ink2, at: NSPoint(x: bounds.midX, y: bounds.midY), .bold)
        }
    }

    // One of a few, each shown as a picture: the menu bar's icon, a board's type, a language.
    final class Choice: Press {
        private var label = "", on = false
        private var paint: (NSRect) -> Void = { _ in }
        private var picture: CGFloat = 44  // the picture's height
        override var ring: CGFloat { UI.r2 }

        convenience init(_ label: String, on: Bool, picture: CGFloat = 44, _ paint: @escaping (NSRect) -> Void, _ run: @escaping () -> Void = {}) {
            self.init(label, run)
            toolTip = nil
            (self.label, self.on, self.picture, self.paint) = (label, on, picture, paint)
            setAccessibilityRole(.radioButton)
            setAccessibilityValue(on)
        }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? Choice else { return }
            (label, on, picture, paint) = (new.label, new.on, new.picture, new.paint)
        }

        override func draw(_ dirty: NSRect) {
            fill(bounds, UI.r2, over && isEnabled ? UI.tileOver : UI.tile)
            if on {
                fill(bounds, UI.r2, UI.pickWash)
                edge(bounds, UI.r2, UI.pick, 2)
            }
            let words = measure(label, UI.font(UI.body, .semibold), width: bounds.width - 16, lines: 2).height
            let top = (bounds.height - picture - 10 - words) / 2
            paint(NSRect(x: 0, y: top, width: bounds.width, height: picture))
            put(label, UI.font(UI.body, .semibold), isEnabled ? UI.ink : UI.ink3, NSRect(x: 8, y: top + picture + 10, width: bounds.width - 16, height: words), .center, lines: 2)
        }
    }
#endif
