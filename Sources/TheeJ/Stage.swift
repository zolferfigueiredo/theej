#if canImport(AppKit)
    import AppKit

    // The board as it sits on the desk, large and live. One view and one focus stop: a click or the arrow keys pick a control,
    // and so does moving the real one. A knob or fader dragged onto another takes what it does there.
    final class Stage: Flat {
        enum Shape {
            case dial(center: NSPoint, diameter: CGFloat)
            case fader(x: CGFloat, top: CGFloat, length: CGFloat, cap: NSSize)
            case key(NSRect, glyph: String?, symbol: String?)
        }

        struct Part {
            var control: Int
            var shape: Shape
            var cell: NSRect  // what a click hits and a pick outlines
            var label: NSRect?
            var beside = false  // its words stand to the right of it, not under it

            // Where its level shows. The rest of it stays as it is while it moves.
            var moves: [NSRect] {
                switch shape {
                case .dial(let c, let d): return [NSRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d).insetBy(dx: -8, dy: -8)]
                case .fader(let x, let top, let length, let cap):
                    let slot = NSRect(x: x - cap.width / 2, y: top, width: cap.width, height: length).insetBy(dx: -8, dy: -22)
                    guard let label else { return [slot] }
                    return [slot, beside ? label : NSRect(x: label.minX, y: label.minY, width: label.width, height: 28)]
                case .key: return [cell]
                }
            }
        }

        // What the plate is used for besides picking.
        enum Mode: Equatable {
            case use
            case arrange
            case calibrate(want: Set<Int>, found: Set<Int>)
        }

        private(set) var board: Board, live: Live, picked: Int?, mode: Mode
        var onPick: (Int) -> Void = { _ in }
        var onMoveJobs: (Int, Int) -> Void = { _, _ in }
        var onMove: (Int, Board.Move) -> Void = { _, _ in }
        var onPlace: (Int, Int, Int) -> Void = { _, _, _ in }  // a control, its new row and its place in it
        var onDone: () -> Void = {}  // arranging ends

        init(_ board: Board, _ live: Live, picked: Int? = nil, mode: Mode = .use) {
            (self.board, self.live, self.picked, self.mode) = (board, live, picked, mode)
            super.init(frame: .zero)
            focusRingType = .none  // the line round the picked control gets thicker instead
        }

        required init?(coder: NSCoder) { nil }

        override var acceptsFirstResponder: Bool { true }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Stage else { return false }
            if board != new.board { drag = nil }
            let told = picked != new.picked
            (board, live, picked, mode) = (new.board, new.live, new.picked, new.mode)
            (onPick, onMoveJobs, onMove, onPlace, onDone) = (new.onPick, new.onMoveJobs, new.onMove, new.onPlace, new.onDone)
            plan = nil
            needsDisplay = true
            if told, window?.firstResponder === self, let picked, let element = spoken[picked] {
                NSAccessibility.post(element: element, notification: .focusedUIElementChanged)
            }
            return true
        }

        // The real board moves many times a second, so only what changed is drawn again.
        func show(_ new: Live) {
            let old = live
            live = new
            func value(_ live: Live, _ control: Int) -> Int? { live.levels.values.indices.contains(control) ? live.levels.values[control] : nil }
            // The mixer's light over a fader goes with the knob above it.
            func hand(_ live: Live, _ control: Int) -> Bool { live.touched == control || board.type == .smc && live.touched == control + 8 }
            for part in parts {
                let control = part.control, lit = old.levels.lit.contains(control)
                if lit != new.levels.lit.contains(control) || hand(old, control) != hand(new, control) || old.levels.muted.contains(control) != new.levels.muted.contains(control) {
                    setNeedsDisplay(Stage.reach(part, lit: true))
                } else if value(old, control) != value(new, control) {
                    part.moves.forEach { setNeedsDisplay($0) }
                }
            }
        }

        // Where it draws: a cap throws a shadow past its edge, and a lit key its light.
        private static func reach(_ part: Part, lit: Bool) -> NSRect {
            let past: CGFloat = lit ? 14 : part.label == nil ? 8 : 3
            return part.cell.insetBy(dx: -past, dy: -past)
        }

        // Finding and arranging speak of Knob C, so that is what the plate says too.
        private func shown(_ control: Int, on board: Board) -> Face {
            var f = face(board, control, live)
            if mode != .use { (f.label, f.more, f.second, f.empty) = (f.name, 0, "", false) }
            return f
        }

        private func shown(_ control: Int) -> Face {
            var f = plan?.faces[control] ?? shown(control, on: board)
            f.read(live)
            return f
        }

        private static func small(_ f: Face) -> String { f.more > 0 ? "\(f.label) +\(f.more)" : f.label }

        // MARK: Layout

        // Where everything stands and what it says, worked out once for a size and a setup, not for every move of the board.
        private struct Plan {
            var parts: [Part] = []
            var faces: [Int: Face] = [:]
            var changed: Set<Int> = []  // the controls a drop where the pointer is would give something else to do
            var labelFont = UI.font(UI.body, .semibold), besideFont = UI.font(UI.body, .semibold)
        }

        private var plan: Plan?
        var parts: [Part] { ready.parts }

        private var ready: Plan {
            if let plan { return plan }
            var plan = Plan()
            plan.parts = board.type == .smc ? mixer() : rows()
            // While one is dragged onto another, each says already what it would do.
            var after = board
            if let drag, let onto = drag.onto { after.moveJobs(from: drag.control, to: onto) }
            plan.changed = Set(board.controls.indices.filter { board.profile.jobs(of: $0) != after.profile.jobs(of: $0) })
            for part in plan.parts { plan.faces[part.control] = shown(part.control, on: after) }
            if board.type == .smc { plan.labelFont = Stage.words(board, live, bounds.width).font }
            // One size for all the words beside the controls: the larger one only where every word fits it.
            if plan.parts.contains(where: { $0.beside && !wordsFit(plan.faces[$0.control]!.label, plan.besideFont, $0.label!.width) }) {
                plan.besideFont = UI.font(UI.small, .semibold)
            }
            self.plan = plan
            return plan
        }

        override func setFrameSize(_ size: NSSize) {
            if size != frame.size {
                plan = nil
                needsDisplay = true
            }
            super.setFrameSize(size)
            tips()
        }

        // The mixer's words at this width: the larger size where each fits in two lines without breaking a word, else the
        // smaller one in up to three. With how tall they are under the dials, the faders and the bottom row.
        private static func words(_ board: Board, _ live: Live, _ width: CGFloat) -> (font: NSFont, dial: CGFloat, fader: CGFloat, key: CGFloat) {
            func labels(_ controls: [Int]) -> [String] { controls.map { face(board, $0, live) }.filter { !$0.empty }.map(small) }
            let strip = (width - 28) / 8 - 12, key = (width - 116) / 11 + 4
            let rows = [(labels(Array(8..<16)), strip), (labels(Array(0..<8)), strip), (labels(smcBottomNotes.map(noteButton)), key)]
            var font = UI.font(UI.body, .medium)
            let two = measure("X", font).height * 2 + 1
            if !rows.allSatisfy({ row in row.0.allSatisfy { wordsFit($0, font, row.1) && measure($0, font, width: row.1, lines: 3).height <= two } }) { font = UI.font(UI.small, .medium) }
            let tall = rows.map { row in row.0.map { measure($0, font, width: row.1, lines: 3).height }.max() ?? 14 }
            return (font, tall[0], tall[1], tall[2])
        }

        // Everything on the mixer that is not a dial, a key or a fader: its words and the space around them.
        private static func fixed(_ words: (font: NSFont, dial: CGFloat, fader: CGFloat, key: CGFloat), worded: Bool) -> CGFloat {
            24 + 4 + 5 + words.dial + 10 + 18 + 8 + 28 + words.fader + 10 + (worded ? 4 + words.key : 0)
        }

        // A dial, four rows of keys and the bottom row, at the size they are meant to have.
        private static let hardware: CGFloat = 74 + 30 * 4 + 32

        // What the plate asks for, so nothing on it shrinks or loses a word.
        static func needed(_ board: Board, _ live: Live, width: CGFloat) -> CGFloat {
            guard board.type == .smc else { return 380 }
            return fixed(words(board, live, width), worded: true) + hardware
        }

        // The SMC-Mixer: eight strips of a knob over a fader with its M, S, R and Square keys beside it, then the bottom
        // row. The order is the hardware's; the sizes are chosen for the eye and the pointer, not to scale.
        private func mixer() -> [Part] {
            let inner = bounds.insetBy(dx: 14, dy: 12)
            let strip = inner.width / 8
            let words = Stage.words(board, live, bounds.width)
            // All hardware grows and shrinks together. On a short window the bottom row keeps its icons and drops its words first.
            func room(_ worded: Bool) -> CGFloat { (bounds.height - Stage.fixed(words, worded: worded)) / Stage.hardware }
            let worded = room(true) > 0.9
            let scale = max(min(room(worded), 1.7), 0.75)
            let dial = min(74 * scale, strip * 0.72), keyH = min(30 * scale, 46), bottomH = min(32 * scale, 42)
            let capW = min(38, strip * 0.31), zone = capW + 6, gap: CGFloat = strip < 112 ? 8 : 12
            // Four points stay free on either side, for the line round a picked fader.
            let keyW = min(strip * 0.42, 56, strip - 6 - zone - gap - 8)
            // What is left on a tall window goes between the rows.
            let loose = max(bounds.height - Stage.fixed(words, worded: worded) - dial - keyH * 4 - bottomH, 0) / 3
            var parts: [Part] = []
            let dialTop = inner.minY + 4 + loose / 2
            let faderTop = dialTop + dial + 5 + words.dial + 10 + loose
            let labelTop = faderTop + keyH * 4 + 18 + 8
            for i in 0..<8 {
                let x = inner.minX + strip * CGFloat(i)
                let mid = x + strip / 2
                parts.append(
                    Part(
                        control: 8 + i, shape: .dial(center: NSPoint(x: mid, y: dialTop + dial / 2), diameter: dial),
                        cell: NSRect(x: x + 3, y: dialTop - 7, width: strip - 6, height: dial + 14 + words.dial),
                        label: NSRect(x: x + 6, y: dialTop + dial + 5, width: strip - 12, height: words.dial)))
                let group = zone + gap + keyW
                let left = mid - group / 2
                parts.append(
                    Part(
                        control: i, shape: .fader(x: left + zone / 2, top: faderTop + 23, length: keyH * 4 - 17, cap: NSSize(width: capW, height: 22)),
                        cell: NSRect(x: x + 3, y: faderTop - 6, width: strip - 6, height: keyH * 4 + 18 + 46 + words.fader),
                        label: NSRect(x: x + 6, y: labelTop, width: strip - 12, height: 28 + words.fader)))
                for (row, (first, glyph)) in [(16, "M"), (8, "S"), (0, "R"), (24, "□")].enumerated() {
                    let rect = NSRect(x: left + zone + gap, y: faderTop + CGFloat(row) * (keyH + 6), width: keyW, height: keyH)
                    // After its fader, whose cell it lies on: a click takes the last one it hits.
                    parts.append(Part(control: noteButton(first + i), shape: .key(rect, glyph: glyph, symbol: nil), cell: rect, label: nil))
                }
            }
            let symbols = [
                "play.fill", "pause.fill", "circle.fill", "backward.end.fill", "forward.end.fill", "chevron.left.2",
                "chevron.right.2", "arrowtriangle.up.fill", "arrowtriangle.down.fill", "arrowtriangle.left.fill",
                "arrowtriangle.right.fill",
            ]
            let width = (inner.width - 8 - 10 * 8) / 11
            for (i, note) in smcBottomNotes.enumerated() {
                let below = worded ? words.key + 4 : 0
                let rect = NSRect(x: inner.minX + 4 + (width + 8) * CGFloat(i), y: inner.maxY - bottomH - below - loose / 2, width: width, height: bottomH)
                parts.append(
                    Part(
                        control: noteButton(note), shape: .key(rect, glyph: nil, symbol: symbols[i]),
                        cell: worded ? NSRect(x: rect.minX - 3, y: rect.minY - 3, width: width + 6, height: bottomH + below + 6) : rect,
                        label: worded ? NSRect(x: rect.minX - 2, y: rect.maxY + 4, width: width + 4, height: words.key) : nil))
            }
            return parts
        }

        // Any other board: a row per kind, or the rows it was arranged in, as large as they fit.
        private func rows() -> [Part] {
            let rows = board.rows
            guard !rows.isEmpty else { return [] }
            let inner = bounds.insetBy(dx: 20, dy: 18)
            let tall: [ControlKind: CGFloat] = [.knob: 116, .fader: 172, .button: 72]
            let cell = min(inner.width / CGFloat(rows.map(\.count).max()!), 240)
            let kinds = rows.map { row in row.map { board.controls[$0].kind }.max { tall[$0]! < tall[$1]! }! }
            let drawn = kinds.map { tall[$0]! }.reduce(0, +)
            let gap: CGFloat = 16
            // Three rows or more run out of height long before width: words beside the controls let them stay large.
            if rows.count > 2, cell >= 150 {
                let pad: CGFloat = 16
                let gaps = (pad + 8) * CGFloat(rows.count) - 8
                let s = min((inner.height - gaps) / drawn, 1.35)
                let wide = min(116 * s, (cell - 24) * 0.58), mid = 8 + wide / 2
                var y = inner.minY + (inner.height - gaps - drawn * s) / 2, parts: [Part] = []
                for (row, controls) in rows.enumerated() {
                    let shapeH = tall[kinds[row]]! * s
                    let left = inner.midX - cell * CGFloat(controls.count) / 2
                    for (i, control) in controls.enumerated() {
                        let box = NSRect(x: left + cell * CGFloat(i) + 4, y: y, width: cell - 8, height: shapeH + pad)
                        let shape: Shape
                        switch board.controls[control].kind {
                        case .knob: shape = .dial(center: NSPoint(x: box.minX + mid, y: box.midY + 2), diameter: min(wide, shapeH))
                        case .fader: shape = .fader(x: box.minX + mid, top: box.minY + 24, length: box.height - 48, cap: NSSize(width: 46, height: 26))
                        case .button:
                            let side = min(shapeH, wide)
                            shape = .key(NSRect(x: box.minX + mid - side / 2, y: box.midY - side / 2, width: side, height: side), glyph: nil, symbol: nil)
                        }
                        let x = box.minX + mid + wide / 2 + 8
                        parts.append(Part(control: control, shape: shape, cell: box, label: NSRect(x: x, y: box.minY + 4, width: box.maxX - x - 6, height: box.height - 8), beside: true))
                    }
                    y += shapeH + pad + 8
                }
                return parts
            }
            // The words under a control, as tall as they are at this width.
            func words(_ control: Int) -> CGFloat {
                let f = shown(control), button = board.isButton(control)
                let label = measure(f.label, UI.font(UI.body, button ? .medium : .semibold), width: cell - 20, lines: 2).height
                return label + (f.second.isEmpty ? 0 : 15) + (board.controls[control].kind == .fader ? 28 : 0)
            }
            let texts = rows.map { $0.map(words).max()! }
            let fixed = texts.map { $0 + 24 }.reduce(0, +) + gap * CGFloat(rows.count - 1)
            let s = min(max((inner.height - fixed) / drawn, 0.5), 1.6)
            var y = inner.minY + max((inner.height - fixed - drawn * s) / 2, 0)
            var parts: [Part] = []
            for (row, controls) in rows.enumerated() {
                let shapeH = tall[kinds[row]]! * s, height = shapeH + texts[row] + 24
                let left = inner.midX - cell * CGFloat(controls.count) / 2
                for (i, control) in controls.enumerated() {
                    let box = NSRect(x: left + cell * CGFloat(i), y: y, width: cell, height: height)
                    let shape: Shape
                    switch board.controls[control].kind {
                    case .knob: shape = .dial(center: NSPoint(x: box.midX, y: y + 6 + shapeH / 2), diameter: min(shapeH - 4, cell - 28))
                    case .fader: shape = .fader(x: box.midX, top: y + 24, length: shapeH - 36, cap: NSSize(width: 46, height: 26))
                    case .button:
                        let side = min(shapeH - 6, cell - 28)
                        shape = .key(NSRect(x: box.midX - side / 2, y: y + 8, width: side, height: side), glyph: nil, symbol: nil)
                    }
                    parts.append(
                        Part(
                            control: control, shape: shape, cell: box.insetBy(dx: 5, dy: 0),
                            label: NSRect(x: box.minX + 10, y: y + shapeH + 13, width: cell - 20, height: texts[row])))
                }
                y += height + gap
            }
            return parts
        }

        // MARK: Drawing

        override func draw(_ dirty: NSRect) {
            fill(bounds, UI.r3, UI.plate)
            edge(bounds, UI.r3, UI.line)
            let plan = ready
            if plan.parts.isEmpty { put(tr("board.empty"), UI.font(UI.title), UI.ink2, bounds, .center, middle: true) }
            // One being moved leaves a shadow of itself behind.
            let lifted = mode == .arrange && drag?.moving == true ? drag?.control : nil
            for part in plan.parts where needsToDraw(Stage.reach(part, lit: live.levels.lit.contains(part.control))) {
                let f = shown(part.control)
                var quiet = part.control == lifted
                if case .calibrate(let want, let found) = mode { quiet = !want.contains(part.control) && !found.contains(part.control) }
                // Only a control of the same kind can take what another does.
                if mode == .use, let drag, drag.moving { quiet = !isLike(part.control, drag.control) }
                if quiet {
                    NSGraphicsContext.current?.cgContext.setAlpha(0.32)
                    NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                }
                outline(part)
                draw(part, f)
                if quiet {
                    NSGraphicsContext.current?.cgContext.endTransparencyLayer()
                    NSGraphicsContext.current?.cgContext.setAlpha(1)
                }
                badge(part, f)
            }
            // On top, so a neighbour never covers it.
            if let part = plan.parts.first(where: { $0.control == picked }), picked != lifted { ring(part) }
            if let drag, drag.moving { draw(drag) }
        }

        private var besideFont: NSFont { ready.besideFont }
        private var labelFont: NSFont { ready.labelFont }

        private func radius(_ part: Part) -> CGFloat {
            if case .key(let r, _, _) = part.shape, part.label == nil { return min(r.width, r.height) < 50 ? UI.r1 : UI.r2 }
            return UI.r2
        }

        private func outline(_ part: Part) {
            guard part.label != nil else { return }
            if part.control == picked { fill(part.cell, radius(part), UI.pickWash) }
            // What a drop would change, already with its new words on it.
            if part.control != picked, ready.changed.contains(part.control) { fill(part.cell, radius(part), UI.pickWash) }
            // A hand on the real one shows for a second.
            if part.control == live.touched { fill(part.cell, radius(part), UI.pickWash) }
            if mode == .arrange, part.control != picked { edge(part.cell, radius(part), UI.ink3.withAlphaComponent(0.6), 1, dash: [4, 4]) }
        }

        // One line round what is picked, thicker while the plate has the keyboard.
        private func ring(_ part: Part) {
            let focused = window?.firstResponder === self
            let r = part.label == nil ? part.cell.insetBy(dx: -3, dy: -3) : part.cell
            edge(r, radius(part) + (part.label == nil ? 3 : 0), UI.pick, focused ? 3 : 2)
        }

        private func draw(_ part: Part, _ f: Face) {
            // The words are left alone where only the level above them moved.
            let label = part.label.flatMap { needsToDraw($0.insetBy(dx: -4, dy: -4)) ? $0 : nil }
            switch part.shape {
            case .dial(let center, let d):
                drawDial(f, center: center, diameter: d)
                guard let box = label else { return }
                if part.beside { return besideWords(f, box) }
                words(f, box, small: board.type == .smc)
            case .fader(let x, let top, let length, let size):
                drawFader(f, x: x, top: top, length: length, cap: size)
                // The mixer has a light over each fader, which blinks while the knob above it turns.
                if board.type == .smc { drawLight(NSPoint(x: x, y: top - 18), on: live.touched == part.control + 8) }
                guard let box = label else { return }
                if part.beside { return besideWords(f, box, level: true) }
                faderWords(f, box)
            case .key(let r, let glyph, let name):
                drawKey(f, r, glyph: glyph, symbolName: name, pressed: live.touched == part.control)
                guard let box = label else { return }
                if part.beside { return besideWords(f, box) }
                // An empty key on the mixer says so by carrying nothing but its own mark.
                if name != nil, f.empty { return }
                if name == nil { return words(f, box, small: false, .medium) }
                put(f.label, labelFont, UI.ink, box, .center, lines: 3)
            }
        }

        // An empty control says so without weight.
        private func quiet(_ size: CGFloat) -> NSFont { UI.font(size) }

        private func words(_ f: Face, _ box: NSRect, small: Bool, _ weight: NSFont.Weight = .semibold) {
            let ink = f.empty ? UI.ink2 : UI.ink
            if small {
                put(Stage.small(f), f.empty ? quiet(labelFont.pointSize) : labelFont, ink, box, .center, lines: 3)
                return
            }
            let used = put(f.label, f.empty ? quiet(UI.body) : UI.font(UI.body, weight), ink, box, .center, lines: 2)
            put(f.second, UI.font(UI.small), UI.ink2, NSRect(x: box.minX, y: box.minY + used + 1, width: box.width, height: 14), .center)
        }

        // To the right of a control: a fader's icon and level, what it does, and how much more.
        private func besideWords(_ f: Face, _ box: NSRect, level: Bool = false) {
            let head: CGFloat = level && !f.empty ? 30 : 0
            let h = measure(f.label, besideFont, width: box.width, lines: 4).height
            // Another job is always named; a device only where its name fits the line.
            let second = f.more > 0 || measure(f.second, UI.font(UI.small)).width <= box.width ? f.second : ""
            let extra = second.isEmpty ? 0 : measure(second, UI.font(UI.small), width: box.width, lines: 2).height + 1
            var y = box.midY - (head + h + extra) / 2
            if head > 0 {
                f.icon?(20, NSPoint(x: box.minX + 11, y: y + 12), UI.ink)
                let value = levelWords(f)
                put(value.0, UI.digits(UI.title, .semibold), value.1, NSRect(x: box.minX + 30, y: y, width: box.width - 30, height: 24), middle: true)
                if f.lost || f.blocked || f.gone { mark(NSPoint(x: box.minX + 1, y: y + 3)) }
                y += head
            }
            put(f.label, f.empty ? quiet(besideFont.pointSize) : besideFont, f.empty ? UI.ink2 : UI.ink, NSRect(x: box.minX, y: y, width: box.width, height: h), lines: 4)
            if extra > 0 { put(second, UI.font(UI.small), UI.ink2, NSRect(x: box.minX, y: y + h + 1, width: box.width, height: extra), lines: 2) }
        }

        private func levelWords(_ f: Face) -> (String, NSColor) {
            f.muted ? (tr("muted"), UI.muted) : f.unread ? ("?", UI.ink2) : (f.percent, UI.ink)
        }

        // A fader has no room on its cap, so its icon sits under it beside the level.
        private func faderWords(_ f: Face, _ box: NSRect) {
            let (value, color) = f.empty ? ("", UI.ink) : levelWords(f)
            let font = UI.digits(UI.body, .semibold)
            let wide = value.isEmpty ? 0 : measure(value, font).width
            let icon: CGFloat = f.icon == nil ? 0 : 22
            let start = box.midX - (icon + (icon > 0 && wide > 0 ? 7 : 0) + wide) / 2
            f.icon?(icon, NSPoint(x: start + icon / 2, y: box.minY + 13), UI.ink)
            if f.lost || f.blocked || f.gone { mark(NSPoint(x: start + 1, y: box.minY + 4)) }
            put(value, font, color, NSRect(x: start + icon + (icon > 0 ? 7 : 0), y: box.minY, width: wide + 2, height: 26), middle: true)
            words(f, NSRect(x: box.minX, y: box.minY + 28, width: box.width, height: box.height - 28), small: board.type == .smc)
        }

        // What stands in the way of a control, on its corner; a fader wears it on its icon instead.
        private func badge(_ part: Part, _ f: Face) {
            var corner: NSPoint
            switch part.shape {
            case .dial(let c, let d): corner = NSPoint(x: c.x + d * 0.36, y: c.y - d * 0.36)
            case .fader(let x, let top, _, let size): corner = NSPoint(x: x + size.width / 2 + 6, y: top - 4)
            case .key(let r, _, _): corner = NSPoint(x: r.maxX - 2, y: r.minY + 2)
            }
            if case .calibrate(let want, let found) = mode {
                if found.contains(part.control), !want.contains(part.control) { mark(corner, "checkmark", UI.good) }
            } else if f.lost || f.blocked || f.gone {
                if case .fader = part.shape, !f.empty { return }
                mark(corner)
            }
        }

        private func mark(_ at: NSPoint, _ name: String = "exclamationmark", _ color: NSColor = UI.warn) {
            fill(NSRect(x: at.x - 10, y: at.y - 10, width: 20, height: 20), 10, UI.plate)
            fill(NSRect(x: at.x - 8, y: at.y - 8, width: 16, height: 16), 8, color)
            putSymbol(name, 9, UI.plate, at: at, .black)
        }

        // MARK: Picking

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            let point = convert(event.locationInWindow, from: nil)
            guard let part = parts.last(where: { $0.cell.contains(point) }) else { return }
            drag = Drag(control: part.control, start: point, at: point)
            onPick(part.control)
        }

        override func keyDown(with event: NSEvent) {
            let arrow = [123: (-1, Board.Move.left), 126: (-1, .up), 124: (1, .right), 125: (1, .down)][Int(event.keyCode)]
            if event.keyCode == 53, drag?.moving == true {
                drag = nil
            } else if event.keyCode == 53, mode == .arrange {
                onDone()
            } else if let move = arrow?.1, mode == .arrange, let picked {
                onMove(picked, move)
            } else if let (step, _) = arrow, event.modifierFlags.contains(.option), let picked, let next = neighbour(picked, step) {
                onMoveJobs(picked, next)
            } else if let (step, _) = arrow {
                // With nothing picked, any arrow starts at the first.
                let order = parts.map(\.control), at = order.firstIndex(of: picked ?? -1).map { $0 + step } ?? 0
                if order.indices.contains(at) { onPick(order[at]) }
            } else {
                super.keyDown(with: event)
            }
        }

        // MARK: Moving

        // A control being dragged: in use what it does, while arranging the control itself.
        private struct Drag {
            var control: Int
            var start: NSPoint, at: NSPoint
            var moving = false  // past the first few points, so a click stays a click
            var onto: Int?  // the control under the pointer that would take what it does
            var spot: Spot?
        }

        // Where a control would stand, with the line that says so.
        private struct Spot {
            var row: Int, place: Int
            var line: NSRect
        }

        private var drag: Drag? {
            didSet {
                if drag?.onto != oldValue?.onto { plan = nil }
                if drag?.moving == true || oldValue?.moving == true { needsDisplay = true }
            }
        }

        private func isLike(_ control: Int, _ other: Int) -> Bool {
            !board.isButton(control) && !board.isButton(other) && board.controls[control].kind == board.controls[other].kind
        }

        // The next or previous one of its kind, in the order moving goes through them.
        private func neighbour(_ control: Int, _ step: Int) -> Int? {
            guard mode == .use, !board.isButton(control), !board.profile.jobs(of: control).isEmpty else { return nil }
            let like = board.controls.indices.filter { isLike($0, control) }
            guard let at = like.firstIndex(of: control), like.indices.contains(at + step) else { return nil }
            return like[at + step]
        }

        private func canDrag(_ control: Int) -> Bool {
            mode == .arrange
                || mode == .use && !board.isButton(control) && !board.profile.jobs(of: control).isEmpty
                    && board.controls.indices.contains { $0 != control && isLike($0, control) }
        }

        override func mouseDragged(with event: NSEvent) {
            guard var drag else { return }
            drag.at = convert(event.locationInWindow, from: nil)
            if !drag.moving {
                guard hypot(drag.at.x - drag.start.x, drag.at.y - drag.start.y) > 4, canDrag(drag.control) else { return }
                drag.moving = true
            }
            NSCursor.closedHand.set()
            if mode == .arrange {
                drag.spot = spot(for: drag.control, at: drag.at)
            } else {
                drag.onto = parts.first { $0.control != drag.control && isLike($0.control, drag.control) && $0.cell.contains(drag.at) }?.control
            }
            self.drag = drag
        }

        override func mouseUp(with event: NSEvent) {
            guard let drag else { return }
            self.drag = nil
            guard drag.moving else { return }
            NSCursor.arrow.set()
            if let onto = drag.onto { onMoveJobs(drag.control, onto) }
            if let spot = drag.spot { onPlace(drag.control, spot.row, spot.place) }
        }

        private func draw(_ drag: Drag) {
            guard let part = parts.first(where: { $0.control == drag.control }) else { return }
            if mode == .arrange {
                NSGraphicsContext.saveGraphicsState()
                let moved = NSAffineTransform()
                moved.translateX(by: drag.at.x - drag.start.x, yBy: drag.at.y - drag.start.y)
                moved.concat()
                NSGraphicsContext.current?.cgContext.setAlpha(0.7)
                NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                fill(part.cell, UI.r2, UI.pickWash)
                draw(part, shown(drag.control))
                edge(part.cell, UI.r2, UI.pick, 2)
                NSGraphicsContext.current?.cgContext.endTransparencyLayer()
                NSGraphicsContext.restoreGraphicsState()
                // On top, as the one being moved is mostly over it.
                if let line = drag.spot?.line { fill(line, 1.5, UI.pick) }
                return
            }
            if let onto = parts.first(where: { $0.control == drag.onto }) { edge(onto.cell, UI.r2, UI.pick, 3) }
            // What is on its way hangs from the pointer.
            let f = face(board, drag.control, live), words = Stage.small(f), font = UI.font(UI.body, .semibold)
            let size = NSSize(width: min(measure(words, font).width, 220) + 56, height: 40)
            let chip = NSRect(
                x: min(max(drag.at.x + 10, 8), bounds.width - size.width - 8), y: min(max(drag.at.y + 12, 8), bounds.height - size.height - 8),
                width: size.width, height: size.height)
            shadowed(4, 12, 0.45) { fill(chip, UI.r1, UI.tileOver) }
            edge(chip, UI.r1, UI.pick, 1.5)
            f.icon?(20, NSPoint(x: chip.minX + 24, y: chip.midY), UI.ink)
            put(words, font, UI.ink, NSRect(x: chip.minX + 42, y: chip.minY, width: chip.width - 52, height: chip.height), middle: true)
        }

        // Among the others of the row the pointer is in, or past the first or last row in a new one. Nil where it already is.
        private func spot(for control: Int, at point: NSPoint) -> Spot? {
            let rows = board.rows.map { row in row.compactMap { control in parts.first { $0.control == control }?.cell } }
            guard let first = rows.first?.first, let last = rows.last?.first else { return nil }
            let left = rows.joined().map(\.minX).min()!, right = rows.joined().map(\.maxX).max()!
            var spot: Spot
            if point.y < first.minY + 4 {
                spot = Spot(row: -1, place: 0, line: NSRect(x: left, y: first.minY - 7, width: right - left, height: 3))
            } else if point.y > last.maxY - 4 {
                spot = Spot(row: rows.count, place: 0, line: NSRect(x: left, y: last.maxY + 4, width: right - left, height: 3))
            } else {
                let row = rows.indices.min { away(rows[$0][0], point.y) < away(rows[$1][0], point.y) }!
                let others = zip(board.rows[row], rows[row]).filter { $0.0 != control }.map(\.1)
                let place = others.filter { $0.midX < point.x }.count
                guard !others.isEmpty else { return nil }
                let x = place == 0 ? others[0].minX - 4 : place == others.count ? others[place - 1].maxX + 4 : (others[place - 1].maxX + others[place].minX) / 2
                spot = Spot(row: row, place: place, line: NSRect(x: x - 1.5, y: others[0].minY, width: 3, height: others[0].height))
            }
            var after = board
            after.place(control, row: spot.row, at: spot.place)
            return after.rows == board.rows ? nil : spot
        }

        private func away(_ cell: NSRect, _ y: CGFloat) -> CGFloat { max(cell.minY - y, y - cell.maxY, 0) }

        // The way without dragging: every other control of its kind, by name.
        private func moves(_ control: Int) -> [Int] {
            guard mode == .use, !board.isButton(control), !board.profile.jobs(of: control).isEmpty else { return [] }
            return board.controls.indices.filter { $0 != control && isLike($0, control) }
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            let point = convert(event.locationInWindow, from: nil)
            guard let control = parts.last(where: { $0.cell.contains(point) })?.control, !moves(control).isEmpty else { return nil }
            onPick(control)
            return NSMenu(moves(control).map { other in (tr("jobs.move_to", ["name": board.controlName(other)]), { [weak self] in self?.onMoveJobs(control, other) }) })
        }

        // Nothing on the plate shows that a control can be dragged, so its tooltip does.
        private func tips() {
            removeAllToolTips()
            for part in parts where canDrag(part.control) && mode == .use { addToolTip(part.cell, owner: self, userData: nil) }
        }

        @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
            drag?.moving == true ? "" : tr("jobs.drag")
        }

        // MARK: VoiceOver: each control is a button that says its name, everything it does and its level.

        private var spoken: [Int: Spoken] = [:]  // kept, so VoiceOver's place is too

        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
        override func accessibilityLabel() -> String? { board.name }
        override var accessibilityFocusedUIElement: Any? { picked.flatMap { spoken[$0] } ?? self }
        override func accessibilityChildren() -> [Any]? {
            spoken = spoken.filter { control, _ in parts.contains { $0.control == control } }
            return parts.map { part in
                let control = part.control, element = spoken[control] ?? Spoken(control, on: self)
                spoken[control] = element
                element.setAccessibilityCustomActions(
                    moves(control).map { other in
                        NSAccessibilityCustomAction(name: tr("jobs.move_to", ["name": board.controlName(other)])) { [weak self] in
                            self?.onMoveJobs(control, other)
                            return true
                        }
                    })
                return element
            }
        }

        // All its jobs, though the drawing has room for the first one only.
        private func words(for control: Int) -> String {
            let f = face(board, control, live)
            let all =
                f.isButton
                ? (board.buttonKey(control).flatMap { board.profile.buttons[$0] } ?? []).map { actionTitle($0, on: board) }
                : board.profile.jobs(of: control).map(jobLabel)
            let state = f.lost ? tr("needs_calibration") : f.muted ? tr("muted") : f.empty ? "" : f.percent
            return ((all.isEmpty ? [tr("job.nothing")] : all) + [state]).filter { !$0.isEmpty }.joined(separator: ", ")
        }

        // VoiceOver asks one it already has, so each says how its control is now.
        private final class Spoken: NSAccessibilityElement {
            private let control: Int
            private weak var stage: Stage?

            init(_ control: Int, on stage: Stage) {
                (self.control, self.stage) = (control, stage)
                super.init()
                setAccessibilityRole(.button)
                setAccessibilityParent(stage)
            }

            override func accessibilityLabel() -> String? { stage?.board.controlName(control) }
            override func accessibilityValue() -> Any? { stage?.words(for: control) }
            override func isAccessibilitySelected() -> Bool { stage?.picked == control }
            override func accessibilityFrame() -> NSRect {
                guard let stage, let part = stage.parts.first(where: { $0.control == control }) else { return .zero }
                return NSAccessibility.screenRect(fromView: stage, rect: part.cell)
            }
            override func accessibilityPerformPress() -> Bool {
                stage?.onPick(control)
                return stage != nil
            }
        }

        // MARK: Small

        // The board as a picture a few dozen points wide, to tell boards apart in the head and by type.
        static func mini(_ board: Board, in r: NSRect, ink: NSColor) {
            ink.setFill()
            ink.setStroke()
            if board.type == .smc {
                let step = r.width / 8
                for i in 0..<8 {
                    let x = r.minX + step * (CGFloat(i) + 0.5)
                    NSBezierPath(ovalIn: NSRect(x: x - step * 0.34, y: r.minY, width: step * 0.68, height: step * 0.68)).fill()
                    let top = r.minY + step * 1.15, bottom = r.maxY
                    fill(NSRect(x: x - 0.5, y: top, width: 1, height: bottom - top), 0.5, ink.withAlphaComponent(0.45))
                    let at = [0.3, 0.55, 0.4, 0.2, 0.65, 0.5, 0.35, 0.6][i] as CGFloat
                    fill(NSRect(x: x - step * 0.4, y: top + (bottom - top) * at - 1, width: step * 0.8, height: max(step * 0.5, 2.5)), 1, ink)
                }
                return
            }
            let rows = board.rows
            guard !rows.isEmpty else { return }
            let weights = rows.map { row -> CGFloat in row.contains { board.controls[$0].kind == .fader } ? 1.8 : 1 }
            let unit = r.height / (weights.reduce(0, +) + 0.35 * CGFloat(rows.count - 1))
            let step = min(r.width / CGFloat(rows.map(\.count).max()!), unit * 1.5)
            var y = r.minY
            for (i, row) in rows.enumerated() {
                let left = r.midX - step * CGFloat(row.count) / 2, h = unit * weights[i]
                for (k, control) in row.enumerated() {
                    let x = left + step * (CGFloat(k) + 0.5), side = min(step * 0.7, h * 0.82)
                    switch board.controls[control].kind {
                    case .knob: NSBezierPath(ovalIn: NSRect(x: x - side / 2, y: y + (h - side) / 2, width: side, height: side)).fill()
                    case .button: fill(NSRect(x: x - side * 0.44, y: y + (h - side * 0.88) / 2, width: side * 0.88, height: side * 0.88), side * 0.2, ink)
                    case .fader:
                        fill(NSRect(x: x - 0.5, y: y, width: 1, height: h), 0.5, ink.withAlphaComponent(0.45))
                        fill(NSRect(x: x - step * 0.3, y: y + h * (0.3 + 0.12 * CGFloat(k % 4)), width: step * 0.6, height: 2.5), 1, ink)
                    }
                }
                y += h + unit * 0.35
            }
        }
    }
#endif
