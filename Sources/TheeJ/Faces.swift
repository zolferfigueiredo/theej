#if canImport(AppKit)
    import AppKit

    // What one control shows, whichever way it is drawn.
    struct Face {
        var control = 0
        var name = ""  // Knob B
        var label = ""  // Music
        var more = 0  // jobs or actions after the first
        var second = ""  // the line under the label: the other job by name, how many more, or the device it reaches
        var icon: ((CGFloat, NSPoint, NSColor) -> Void)?  // size, centre, colour for a symbol
        var level: CGFloat?  // where the control stands, 0 to 1, nil until it has been read
        var curve = Curve.linear  // what its first job makes of that
        var isButton = false
        var empty = false
        var muted = false
        var lost = false  // calibration has not found it
        var blocked = false  // macOS has not allowed TheeJ to set this app
        var gone = false  // the app or screen is not there
        var lit = false  // its light is on
        var unread = false  // the board is there, but this control has not said where it stands

        var percent: String { level.map { "\(TheeJ.percent(curve.level(Float32($0))))%" } ?? "" }

        // What changes by itself, many times a second: its level, its mute and its light.
        mutating func read(_ live: Live) {
            lit = isButton && live.levels.lit.contains(control)
            guard !isButton else { return }
            level = control < live.levels.values.count && live.levels.values[control] >= 0 ? CGFloat(live.levels.values[control]) / 1023 : nil
            unread = level == nil && live.link == .connected && !lost && !empty
            muted = live.levels.muted.contains(control)
        }
    }

    // An app's icon carries its own margin, a symbol in squareIcon almost none, so both are drawn to look alike. The picture is made
    // once for each size and colour, not each time the board moves. The colour is fixed first, as light and dark ones differ.
    private func icon(_ grow: CGFloat, alpha: CGFloat = 1, _ make: @escaping (NSColor) -> NSImage?) -> (CGFloat, NSPoint, NSColor) -> Void {
        struct Key: Hashable { var side: CGFloat, color: NSColor }
        var made: [Key: NSImage] = [:]
        return { size, center, color in
            let key = Key(side: size * grow, color: color.usingColorSpace(.sRGB) ?? color)
            if made[key] == nil, let image = make(key.color) {
                made[key] = NSImage(size: NSSize(width: key.side, height: key.side), flipped: false) { square in
                    putImage(image, key.side, at: NSPoint(x: square.midX, y: square.midY), alpha: alpha)
                    return true
                }
            }
            putImage(made[key], key.side, at: center)
        }
    }

    func jobFace(_ job: Target, _ live: Live) -> (CGFloat, NSPoint, NSColor) -> Void {
        if case .app(let id) = job {
            let gone = live.away(job)
            return icon(1.24, alpha: gone ? 0.4 : 1) { _ in gone ? NSWorkspace.shared.icon(for: .applicationBundle) : appIcon(id) }
        }
        return icon(1.14) { jobIcon(job, tint: $0) }
    }

    func actionFace(_ action: String) -> (CGFloat, NSPoint, NSColor) -> Void {
        // F13 to F20 have no picture: the key says its name.
        if let key = functionKeys.first(where: { $0.action == action }) {
            return { size, center, color in put(key.title, UI.font(size * 0.62, .semibold), color, NSRect(x: center.x - 30, y: center.y - size, width: 60, height: size * 2), .center, middle: true) }
        }
        if let id = appToOpen(action) ?? appToClose(action), appIcon(id) != nil {
            let app = icon(1.24) { _ in appIcon(id) }
            return { size, center, color in
                app(size, center, color)
                // Close keeps the app's icon and says what happens to it.
                guard appToClose(action) != nil else { return }
                let at = NSPoint(x: center.x + size * 0.46, y: center.y + size * 0.42), r = size * 0.26
                fill(NSRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2), r, color)
                putSymbol("xmark", r, UI.slot, at: at, .black)
            }
        }
        return icon(1.14) { actionIcon(action, tint: $0) }
    }

    func face(_ board: Board, _ control: Int, _ live: Live) -> Face {
        var face = Face()
        face.control = control
        face.name = board.controlName(control)
        if board.isButton(control) {
            face.isButton = true
            let actions = board.buttonKey(control).flatMap { board.profile.buttons[$0] } ?? []
            face.lost = board.type != .smc && board.controls[control].input == nil
            face.empty = actions.isEmpty
            face.label = actions.first.map { buttonLabel($0, on: board) } ?? tr("job.empty")
            face.more = max(actions.count - 1, 0)
            face.second = actions.count == 2 ? buttonLabel(actions[1], on: board) : moreWords(face.more)
            face.icon = actions.first.map(actionFace)
            face.read(live)
            return face
        }
        let jobs = board.profile.jobs(of: control)
        face.lost = board.controls.indices.contains(control) && board.controls[control].input == nil
        face.empty = jobs.isEmpty
        face.label = jobs.first.map { jobLabel($0) } ?? tr("job.empty")
        face.more = max(jobs.count - 1, 0)
        face.second = jobs.count == 2 ? jobLabel(jobs[1]) : jobs.count == 1 ? reach(jobs[0], live) : moreWords(face.more)
        face.icon = jobs.first.map { jobFace($0, live) }
        face.curve = jobs.first.map { board.curve(control).on($0) } ?? .linear
        face.blocked = live.blockedApps && jobs.contains(where: \.capturesSound)
        face.gone = jobs.contains { live.away($0) }
        face.read(live)
        return face
    }

    private func moreWords(_ n: Int) -> String { n > 0 ? tr("more", ["n": n]) : "" }

    // The device behind a job, where the job's own name does not say it.
    private func reach(_ job: Target, _ live: Live) -> String {
        switch job {
        case .master, .microphone, .systemSounds, .brightness, .contrast: live.devices[job] ?? ""
        default: ""
        }
    }

    // A job in full, but an app by name alone.
    func jobLabel(_ job: Target) -> String {
        // An app that is gone has no name left to ask for: the end of its id reads better than all of it.
        if case .app(let id) = job, appName(id) == id { return id.split(separator: ".").last.map { $0.capitalized } ?? id }
        return title(job)
    }

    // An action as a key's label: the app or site itself where there is one.
    func buttonLabel(_ action: String, on board: Board) -> String {
        if let id = appToOpen(action) { return appName(id) }
        if let url = website(action) { return url.host ?? url.absoluteString }
        if let keys = pressedKeys(action), !functionKeys.contains(where: { $0.action == action }) { return keys.label }
        return actionTitle(action, on: board)
    }

    // MARK: Hardware

    // A raised black cap, as on the app icon.
    func cap(_ path: NSBezierPath, light: CGFloat = 1, lamp: Bool = false) {
        shadowed(2, 5, 0.38) {
            UI.capBottom.setFill()
            path.fill()
        }
        if lamp {
            UI.lamp.setFill()
            path.fill()
        } else {
            NSGradient(starting: UI.capTop.usingColorSpace(.sRGB)!, ending: UI.capBottom.usingColorSpace(.sRGB)!)?.draw(in: path, angle: 90)
        }
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        NSColor.white.withAlphaComponent(lamp ? 0.30 : 0.16).setStroke()
        path.lineWidth = 2
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    // A knob: ticks, the level as an arc, the cap with its white line, what it sets in the middle.
    func drawDial(_ f: Face, center c: NSPoint, diameter d: CGFloat) {
        let r = d / 2
        let small = d < 90
        func at(_ degrees: CGFloat, _ radius: CGFloat) -> NSPoint {
            let a = degrees * .pi / 180
            return NSPoint(x: c.x + radius * sin(a), y: c.y - radius * cos(a))
        }
        for i in 0...10 where f.level != nil {
            let a = -135 + 27 * CGFloat(i)
            let tick = NSBezierPath()
            tick.move(to: at(a, r))
            tick.line(to: at(a, r - (small ? 3 : 5)))
            tick.lineWidth = small ? 1 : 1.5
            tick.lineCapStyle = .round
            UI.ink3.withAlphaComponent(0.7).setStroke()
            tick.stroke()
        }
        let ring = r - (small ? 8 : 13)
        let width: CGFloat = small ? 4 : 6
        func arc(_ from: CGFloat, _ to: CGFloat, _ color: NSColor, dash: [CGFloat] = []) {
            let path = NSBezierPath()
            path.appendArc(withCenter: c, radius: ring, startAngle: from - 90, endAngle: to - 90, clockwise: false)
            path.lineWidth = width
            path.lineCapStyle = dash.isEmpty ? .round : .butt
            if !dash.isEmpty { path.setLineDash(dash, count: dash.count, phase: 0) }
            color.setStroke()
            path.stroke()
        }
        // Not read yet: a broken ring without marks or a pointer, never a level of 0%.
        let part = ring * 270 * .pi / 180 / 17
        arc(-135, 135, f.level == nil ? UI.ink3.withAlphaComponent(0.45) : UI.track, dash: f.level == nil ? [part, part] : [])
        if let level = f.level, !f.empty, level > 0.004 { arc(-135, -135 + 270 * level, f.muted ? UI.ink3.withAlphaComponent(0.55) : UI.ink) }
        let capR = ring - (small ? 8 : 13)
        cap(NSBezierPath(ovalIn: NSRect(x: c.x - capR, y: c.y - capR, width: capR * 2, height: capR * 2)))
        if let level = f.level {
            let a = -135 + 270 * level
            let line = NSBezierPath()
            line.move(to: at(a, capR * 0.76))
            line.line(to: at(a, capR * 0.93))
            line.lineWidth = small ? 2.5 : 3.5
            line.lineCapStyle = .round
            UI.mark.setStroke()
            line.stroke()
        }
        f.icon?(capR * (small ? 0.94 : 0.86), c, UI.mark)
        let gap = NSRect(x: c.x - r, y: c.y + max(r * 0.66, capR + (small ? 2 : 6)), width: d, height: small ? 16 : 18)
        if f.muted {
            put(tr("muted"), UI.font(small ? UI.small : UI.body, .semibold), UI.muted, gap, .center, middle: true)
        } else if f.unread {
            put("?", UI.font(small ? UI.body : UI.title, .semibold), UI.ink2, gap, .center, middle: true)
        } else if f.level != nil, !f.empty {
            put(f.percent, UI.digits(d < 60 ? UI.small : small ? UI.body : UI.title, .semibold), UI.ink, gap, .center, middle: true)
        }
    }

    // A fader: the slot with its ticks, the level filled up to the cap.
    func drawFader(_ f: Face, x: CGFloat, top: CGFloat, length: CGFloat, cap size: NSSize) {
        for i in 0...10 {
            let y = top + length * CGFloat(i) / 10
            let long = i % 5 == 0
            for side in [-1, 1] as [CGFloat] {
                let tick = NSRect(x: side < 0 ? x - size.width / 2 - (long ? 7 : 4) + 4 : x + size.width / 2 - 4, y: y - 0.5, width: long ? 7 : 4, height: 1)
                UI.ink3.withAlphaComponent(0.7).setFill()
                tick.fill()
            }
        }
        let slot = NSRect(x: x - 4, y: top - 8, width: 8, height: length + 16)
        fill(slot, 4, UI.groove)
        guard let level = f.level else {
            edge(NSRect(x: x - size.width / 2, y: top + (length - size.height) / 2, width: size.width, height: size.height), 6, UI.ink3, 1.5, dash: [4, 3])
            return
        }
        let y = top + length * (1 - level)
        if !f.empty, level > 0 {
            fill(NSRect(x: x - 2, y: y, width: 4, height: top + length - y + 6), 2, f.muted ? UI.ink3.withAlphaComponent(0.6) : UI.ink)
        }
        let body = NSRect(x: x - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height)
        cap(rounded(body, 6))
        fill(NSRect(x: body.minX + size.width * 0.22, y: y - 1.25, width: size.width * 0.56, height: 2.5), 1.25, UI.mark)
    }

    // A small round light, on or off.
    func drawLight(_ at: NSPoint, on: Bool) {
        if on { NSGradient(starting: UI.lamp.withAlphaComponent(0.5), ending: UI.lamp.withAlphaComponent(0))?.draw(in: NSBezierPath(ovalIn: NSRect(x: at.x - 11, y: at.y - 11, width: 22, height: 22)), relativeCenterPosition: .zero) }
        fill(NSRect(x: at.x - 3, y: at.y - 3, width: 6, height: 6), 3, on ? UI.lamp : UI.ink3.withAlphaComponent(0.7))
    }

    // A button: a key with what it does on it, and on the mixer the letter it carries.
    func drawKey(_ f: Face, _ r: NSRect, glyph: String? = nil, symbolName: String? = nil, pressed: Bool = false) {
        let small = min(r.width, r.height) < 50
        let radius: CGFloat = small ? UI.r1 : UI.r2
        let ink = f.lit ? UI.onLamp : UI.mark
        if f.lit {
            // Its light, thrown on the plate.
            NSGradient(starting: UI.lamp.withAlphaComponent(0.42), ending: UI.lamp.withAlphaComponent(0))?
                .draw(in: rounded(r.insetBy(dx: -10, dy: -10), radius + 10), relativeCenterPosition: .zero)
        }
        cap(rounded(pressed ? r.insetBy(dx: 1, dy: 1) : r, radius), lamp: f.lit)
        let faint = ink.withAlphaComponent(f.lit ? 0.85 : f.empty ? 0.7 : 0.8)
        guard let glyph = glyph ?? symbolName else {
            f.icon?(r.height * 0.42, NSPoint(x: r.midX, y: r.midY), ink)
            return
        }
        let iconSize: CGFloat = min(r.height * 0.5, 17)
        // The key's own mark in the middle of an empty key, else at its left with the action beside it.
        let spot = NSPoint(x: f.empty ? r.midX : r.minX + min(13, r.width * 0.28), y: r.midY)
        if symbolName != nil {
            putSymbol(glyph, 10, faint, at: spot, .semibold)
        } else if glyph == "□" {
            let side: CGFloat = r.height < 50 ? 8 : 13
            edge(NSRect(x: spot.x - side / 2, y: spot.y - side / 2, width: side, height: side), side / 4, faint, side / 5.5)
        } else {
            put(glyph, UI.font(r.height < 50 ? UI.small : UI.large, .semibold), faint, NSRect(x: spot.x - 12, y: spot.y - 11, width: 24, height: 22), .center, middle: true)
        }
        f.icon?(iconSize, NSPoint(x: symbolName != nil ? r.midX + 8 : r.maxX - iconSize / 2 - 6, y: r.midY), ink)
    }
#endif
