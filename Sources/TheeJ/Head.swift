#if canImport(AppKit)
    import AppKit

    // The window's head: the sidebar's button, which board, which of its pages, and undo. The boards are the way around, so
    // they are large.
    final class Head: Flat {
        struct Does {
            var side = {}, add = {}, undo = {}, redo = {}, arrange = {}
            var board: (Int) -> Void = { _ in }, page: (Int) -> Void = { _ in }
        }

        static let height: CGFloat = 8 + BoardCard.tall + 8
        static let mid: CGFloat = 8 + BoardCard.tall / 2
        private let side: Push, more = MenuCard(tr("boards.add")), add: Push
        private var cards: [BoardCard]
        private let words: Tabs, icons: Tabs, pages: Box, undo: Box, arrange: Push

        // In General and About no board is open: `shown` is nil and there are no pages. In About there is nothing to undo.
        init(
            _ boards: [(Board, Live)], shown: Int?, pages names: [(String, String)], page: Int, undoable: (back: Bool, forth: Bool)?, arrange: Bool, thin: Bool,
            _ does: Does = Does()
        ) {
            side = sideButton(thin: thin, does.side)
            cards = boards.enumerated().map { i, board in
                let card = BoardCard(board.0, board.1) { does.board(i) }
                card.on = i == shown
                card.setAccessibilityValue(card.on)
                return card
            }
            add = Push(symbol: "plus", tr("boards.add"), .bare, does.add)
            words = Tabs(names.map(\.0), selected: page, height: 32, inBar: true, does.page)
            icons = Tabs(names.map(\.0), selected: page, symbols: names.map(\.1), height: 32, inBar: true, does.page)
            pages = Box(UI.tile, radius: 18, [words, icons])
            [words, icons].forEach { $0.setFrameOrigin(NSPoint(x: 2, y: 2)) }
            let back = Push(symbol: "arrow.uturn.backward", tr("undo"), .bare, does.undo), forth = Push(symbol: "arrow.uturn.forward", tr("redo"), .bare, does.redo)
            (back.size, forth.size) = (UI.title, UI.title)
            (back.isEnabled, forth.isEnabled) = (undoable?.back == true, undoable?.forth == true)
            undo = Box(UI.tile, radius: 18, [back, forth]) { _ in
                back.set(4, 2, 32, 32); forth.set(38, 2, 32, 32)
            }
            self.arrange = Push(symbol: "square.grid.2x2", tr("arrange"), .plain, does.arrange)
            self.arrange.ground = UI.tile
            (pages.isHidden, undo.isHidden, self.arrange.isHidden) = (names.isEmpty, undoable == nil, !arrange)
            super.init(frame: .zero)
            ([side] + cards + [more, add, pages, undo, self.arrange]).forEach(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Head else { return false }
            patch(&cards, in: self, with: new.cards)
            return [(side, new.side), (add, new.add), (pages, new.pages), (undo, new.undo), (arrange, new.arrange)].allSatisfy { patch($0, with: $1) }
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            side.set(20, Head.mid - 18, 36, 36)
            var x = side.frame.maxX + 12, right: CGFloat = 0
            // What gives way as the room shrinks: the words of Add board, long names, the words of the pages, the drawings.
            for (added, worded, drawn, cap) in [
                (true, true, true, 250), (false, true, true, 250), (false, true, true, 130), (false, false, true, 250), (false, false, true, 130),
                (false, true, false, 130), (false, false, false, 110),
            ] as [(Bool, Bool, Bool, CGFloat)] {
                cards.forEach { ($0.drawn, $0.cap) = (drawn, cap) }
                add.label = added ? tr("boards.add") : ""
                (words.isHidden, icons.isHidden) = (!worded, worded)
                arrange.label = worded ? tr("arrange") : ""
                right = size.width - 20
                for (view, w) in [(undo, 74), (pages, (worded ? words : icons).intrinsicContentSize.width + 4), (arrange, worded ? arrange.intrinsicContentSize.width : 36)] as [(NSView, CGFloat)]
                where !view.isHidden {
                    view.set(right - w, Head.mid - 18, w, 36)
                    right = view.frame.minX - 12
                }
                if x + wide(cards) <= right - 4 { break }
            }
            // Then the last boards, which wait in a list with Add board.
            var shown = cards
            while x + wide(shown) > right - 4, let last = shown.lastIndex(where: { !$0.on }) {
                shown.remove(at: last)
                let hidden = cards.filter { !shown.contains($0) }
                more.name = tr("boards.more", ["n": hidden.count])
                // One out of sight still says what is wrong with it.
                more.note = hidden.first { $0.how.1 == UI.warn }?.how.0 ?? ""
                more.setAccessibilityLabel([more.name, more.note].filter { !$0.isEmpty }.joined(separator: ", "))
                more.items = hidden.map { ($0.board.name, $0.run) } + [(tr("boards.add"), add.run)]
            }
            cards.forEach { $0.isHidden = !shown.contains($0) }
            for card in shown {
                card.set(x, 8, card.wide, BoardCard.tall)
                x = card.frame.maxX + 8
            }
            (more.isHidden, add.isHidden) = (shown.count == cards.count, shown.count < cards.count)
            more.set(x, 8, more.wide, BoardCard.tall)
            add.set(x, Head.mid - 18, addWidth, 36)
        }

        private var addWidth: CGFloat { add.label.isEmpty ? 36 : add.intrinsicContentSize.width + 8 }
        private func wide(_ shown: [BoardCard]) -> CGFloat { shown.reduce(0) { $0 + $1.wide + 8 } + (shown.count == cards.count ? addWidth : more.wide) }
    }

    // Makes the sidebar thin or wide. It stands before the boards at both widths, never in the sidebar itself.
    func sideButton(thin: Bool, _ run: @escaping () -> Void = {}) -> Push {
        let words = thin ? tr("sidebar.widen") : tr("sidebar.narrow")
        let button = Push(symbol: "sidebar.left", words, .plain, run)
        (button.ground, button.size) = (UI.tile, UI.title)
        return button
    }

    // A board: its drawing, its name, and in words how it is doing.
    final class BoardCard: Press {
        static let tall: CGFloat = 52
        private(set) var board: Board, live: Live
        var on = false, drawn = true, cap: CGFloat = 250
        var heading = ""  // instead of its name, and then it is no button but the page's title
        override var ring: CGFloat { UI.r2 }

        init(_ board: Board, _ live: Live, _ run: @escaping () -> Void = {}) {
            (self.board, self.live) = (board, live)
            super.init(board.name, run)
            toolTip = board.name + "\n" + (live.link == .connected ? tr("connected", ["port": live.port]) : how.0)
            setAccessibilityRole(.radioButton)
            setAccessibilityLabel(board.name + ", " + how.0)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? BoardCard else { return }
            (board, live, on, heading) = (new.board, new.live, new.on, new.heading)
        }

        // As the page's title it is no button.
        override var acceptsFirstResponder: Bool { heading.isEmpty && super.acceptsFirstResponder }
        override func mouseDown(with event: NSEvent) { if heading.isEmpty { super.mouseDown(with: event) } }

        var how: (String, NSColor) { let state = linkWords(live.link); return (state.0, state.1 == UI.ink3 ? UI.ink2 : state.1) }
        private var name: String { heading.isEmpty ? board.name : heading }
        private var large: NSFont { UI.font(drawn ? UI.title : UI.body, .semibold) }
        private var small: NSFont { UI.font(drawn ? UI.body : UI.small, .medium) }
        private var left: CGFloat { drawn ? 76 : 14 }
        private var dot: CGFloat { drawn ? 15 : 13 }
        // A name longer than this is cut. The whole of it is in the tooltip and in the board's settings.
        var wide: CGFloat { left + max(min(measure(name, large).width, cap), measure(how.0, small).width + dot) + (drawn ? 18 : 14) }

        override func draw(_ dirty: NSRect) {
            if heading.isEmpty { fill(bounds, UI.r2, on ? UI.ink : over ? UI.tileOver : UI.tile) }
            // The open one is printed the other way round, so its colours are those of the other appearance.
            let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            on ? NSAppearance(named: dark ? .aqua : .darkAqua)!.performAsCurrentDrawingAppearance(words) : words()
        }

        private func words() {
            let r = bounds, away = live.link != .connected
            if drawn { Stage.mini(board, in: NSRect(x: 16, y: r.midY - 17, width: 48, height: 34), ink: UI.ink.withAlphaComponent(away ? 0.45 : 1)) }
            let (word, color) = how
            let nameH = measure(name, large).height, wordH = measure(word, small).height, top = ((r.height - nameH - wordH - 1) / 2).rounded()
            put(name, large, UI.ink, NSRect(x: left, y: top, width: r.width - left - 12, height: nameH))
            let at = top + nameH + 1, mid = at + wordH / 2, side: CGFloat = drawn ? 8 : 7
            if color == UI.warn {
                putSymbol("exclamationmark.triangle.fill", small.pointSize - 1, color, at: NSPoint(x: left + side / 2 + 0.5, y: mid - 0.5), .bold, inner: on ? UI.window : UI.tile)
            } else {
                let mark = NSRect(x: left, y: mid - side / 2, width: side, height: side)
                away ? edge(mark, side / 2, color, 1.5) : fill(mark, side / 2, color)
            }
            put(word, small, color, NSRect(x: left + dot, y: at, width: r.width - left - dot - 8, height: wordH))
        }
    }

    // Opens the list of the boards that did not fit.
    final class MenuCard: Press {
        var name = "" { didSet { needsDisplay = true } }
        var note = "" { didSet { needsDisplay = true } }
        var items: [(title: String, run: () -> Void)] = []
        override var ring: CGFloat { UI.r2 }
        override func pressed() { NSMenu(items).popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY + 6), in: self) }
        var wide: CGFloat { 14 + max(measure(name, UI.font(UI.body, .semibold)).width, measure(note, UI.font(UI.small, .medium)).width) + 36 }

        override func draw(_ dirty: NSRect) {
            let r = bounds, room = r.width - 46
            fill(r, UI.r2, over ? UI.tileOver : UI.tile)
            put(name, UI.font(UI.body, .semibold), UI.ink, NSRect(x: 14, y: note.isEmpty ? 0 : 9, width: room, height: note.isEmpty ? r.height : 17), middle: note.isEmpty)
            put(note, UI.font(UI.small, .medium), UI.warn, NSRect(x: 14, y: 27, width: room, height: 15))
            putSymbol("chevron.down", 11, UI.ink.withAlphaComponent(0.8), at: NSPoint(x: r.maxX - 19, y: r.midY + 0.5), .bold)
        }
    }
#endif
