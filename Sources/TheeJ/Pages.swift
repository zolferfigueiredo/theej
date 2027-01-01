#if canImport(AppKit)
    import AppKit

    // MARK: Lights

    // What the mixer's lights show now, on the mixer itself, over every pattern as a still miniature.
    final class LightsPage: Flat {
        private var pattern: String, live: Live
        private let title: NSTextField, note: NSTextField
        private var tiles: [LightTile] = []

        init(_ board: Board, _ live: Live, _ pick: @escaping (String) -> Void = { _ in }) {
            pattern = board.lights.isEmpty ? "off" : board.lights
            self.live = live
            title = text(tr("lights." + pattern), UI.huge, .bold)
            note = text(tr("lights_note") + (isEQ(pattern) ? " " + tr("lights.sound") : ""), UI.body, .regular, UI.ink2, lines: 6)
            super.init(frame: .zero)
            tiles = lightPatterns.map { name in LightTile(name, on: name == pattern) { pick(name) } }
            ([title, note] as [NSView] + tiles).forEach(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? LightsPage else { return false }
            (pattern, live) = (new.pattern, new.live)
            _ = patch(title, with: new.title)
            _ = patch(note, with: new.note)
            patch(&tiles, in: self, with: new.tiles)
            return true
        }

        func show(_ new: Live) {
            let (old, had) = (lit, live.levels.values)
            live = new
            for strip in 0..<8 {
                if had.dropFirst(strip).first != new.levels.values.dropFirst(strip).first { setNeedsDisplay(slot(strip)) }
                for row in 0..<4 where old.contains(LightsPage.button(row, strip)) != lit.contains(LightsPage.button(row, strip)) {
                    setNeedsDisplay(key(row, strip).insetBy(dx: -12, dy: -12))
                }
            }
        }

        // The mixer's own lights while it is connected, else what the pattern would show.
        private var lit: Set<Int> { live.link == .connected ? live.levels.lit : Set(LightTile.frame(pattern)) }
        private static func button(_ row: Int, _ strip: Int) -> Int { noteButton([16, 8, 0, 24][row] + strip) }

        // Tiles wide enough for their names, in as many rows as that takes; the mixer gets what is left.
        private var columns: Int { max(Int((bounds.width - 32) / 168), 3) }
        private var lines: Int { (tiles.count + columns - 1) / columns }
        private var stage: NSRect { NSRect(x: 20, y: 0, width: bounds.width - 40, height: max(bounds.height - 12 - CGFloat(lines) * 86, 230)) }
        private var strips: NSRect { NSRect(x: stage.minX + 20, y: stage.minY + 66, width: stage.width - 40, height: stage.height - 66 - 18) }
        private func slot(_ strip: Int) -> NSRect { NSRect(x: strips.minX + strips.width / 8 * CGFloat(strip), y: strips.minY, width: 52, height: strips.height) }
        private func key(_ row: Int, _ strip: Int) -> NSRect {
            let w = strips.width / 8, h = strips.height / 4
            return NSRect(x: strips.minX + w * CGFloat(strip) + 52, y: strips.minY + h * CGFloat(row) + 4, width: w - 62, height: h - 8)
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            let s = stage, wide = title.fittingSize.width + 4
            title.set(s.minX + 26, s.minY + 16, wide, 40)
            let left = title.frame.maxX + 20, room = s.maxX - 26 - left, tall = note.height(at: room)
            note.set(left, title.frame.midY - tall / 2 + 2, room, tall)
            let gap: CGFloat = 8
            let w = (s.width - gap * CGFloat(columns - 1)) / CGFloat(columns), top = s.maxY + 14
            let h = (size.height - top - 14 - gap * CGFloat(lines - 1)) / CGFloat(lines)
            for (i, tile) in tiles.enumerated() { tile.set(s.minX + (w + gap) * CGFloat(i % columns), top + (h + gap) * CGFloat(i / columns), w, h) }
        }

        // The mixer's eight strips with the pattern where it really plays: on the buttons beside the faders, the only ones
        // it may light. The faders are there to find one's way, so they stay in the background.
        override func draw(_ dirty: NSRect) {
            fill(stage, UI.r3, UI.plate)
            edge(stage, UI.r3, UI.line)
            let lit = lit, context = NSGraphicsContext.current?.cgContext
            for strip in 0..<8 {
                if slot(strip).intersects(dirty) {
                    var fader = Face()
                    fader.level = live.levels.values.dropFirst(strip).first.flatMap { $0 < 0 ? nil : CGFloat($0) / 1023 }
                    context?.setAlpha(0.4)
                    context?.beginTransparencyLayer(auxiliaryInfo: nil)
                    drawFader(fader, x: slot(strip).minX + 26, top: strips.minY + 16, length: strips.height - 32, cap: NSSize(width: 32, height: 18))
                    context?.endTransparencyLayer()
                    context?.setAlpha(1)
                }
                for (row, glyph) in ["M", "S", "R", "□"].enumerated() where key(row, strip).insetBy(dx: -12, dy: -12).intersects(dirty) {
                    var f = Face()
                    (f.empty, f.lit) = (true, lit.contains(LightsPage.button(row, strip)))
                    drawKey(f, key(row, strip), glyph: glyph)
                }
            }
        }
    }

    final class LightTile: Press {
        private var name = "", on = false
        private lazy var lit = Set(LightTile.frame(name))

        convenience init(_ name: String, on: Bool, _ run: @escaping () -> Void) {
            self.init(tr("lights." + name), run)
            (self.name, self.on) = (name, on)
            toolTip = nil
            setAccessibilityRole(.radioButton)
            setAccessibilityValue(on)
        }

        override func take(_ new: Press) {
            super.take(new)
            if let new = new as? LightTile { on = new.on }
        }

        // A telling moment of a pattern: about a third of the lights on.
        static func frame(_ name: String) -> [Int] {
            switch name {
            case "off": return []
            case "eq": return eqFrame([0.9, 0.7, 0.8, 0.5, 0.6, 0.35, 0.4, 0.2])
            case "eq2": return eqFrame([0.3, 0.55, 0.85, 1, 1, 0.85, 0.55, 0.3])
            case "eqgame": return eqFrame([1, 0.4, 0.3, 0.7, 0.75, 0.3, 0.5, 0.9])
            case "clock": return clockFrame(DateComponents(calendar: .current, year: 2026, month: 5, day: 1, hour: 10, minute: 47, second: 36).date!)
            case "on", "breathe", "blink": return lightFrame("on", 0)
            default: return (0..<60).map { lightFrame(name, Double($0) * 0.1) }.min { abs($0.count - 11) < abs($1.count - 11) } ?? []
            }
        }

        override func draw(_ dirty: NSRect) {
            fill(bounds, UI.r1, over ? UI.tileOver : UI.tile)
            if on {
                fill(bounds, UI.r1, UI.pickWash)
                edge(bounds, UI.r1, UI.pick, 2)
            }
            let step: CGFloat = min(8.5, (bounds.height - 22) / 4), left: CGFloat = 12
            let top = (bounds.height - step * 4) / 2
            if name == "random" {
                putSymbol("shuffle", 22, UI.ink2, at: NSPoint(x: left + step * 4, y: bounds.midY))
            } else {
                for strip in 0..<8 {
                    for (row, first) in [16, 8, 0, 24].enumerated() {
                        let square = NSRect(x: left + step * CGFloat(strip), y: top + step * CGFloat(row) + 1, width: step - 2, height: step - 2)
                        fill(square, 2, lit.contains(noteButton(first + strip)) ? UI.lamp : UI.track)
                    }
                }
            }
            let x = left + step * 8 + 8
            put(
                tr("lights." + name), UI.font(UI.body, .medium), UI.ink, NSRect(x: x, y: 0, width: bounds.width - x - 10, height: bounds.height), lines: 2,
                middle: true)
        }
    }

    // MARK: Settings

    extension Desk {
        func boardPage(_ board: Board, _ live: Live) -> Form {
            let smc = board.type == .smc
            let (word, color) = linkWords(live.link)
            let state = live.link == .connected ? tr("connected", ["port": live.port]) : word
            let kinds: [(ControlKind, String)] = [(.knob, tr("knobs")), (.fader, tr("list.faders")), (.button, tr("list.buttons"))]
            let counts = kinds.map { kind, name in
                (kind == .button && smc ? smcButtonOrder.count : board.controls.filter { $0.kind == kind }.count, name)
            }.filter { $0.0 > 0 }.map { "\($0.1): \($0.0)" }.joined(separator: ", ")

            var link = [Row(title: tr("status"), control: Beside([status(state, color), push(tr("reconnect")) { [weak self] in self?.reconnect() }], gap: 14))]
            if let forced = forcedPort(board) {
                link.append(Row(title: tr("port"), note: tr("port_forced", ["port": forced]), control: label(short(forced), UI.body, .regular, UI.ink2)))
            } else {
                let ports = ports(board.type, board.port, besides: board.id)
                let list = popup(ports.map(\.title), ports.firstIndex { $0.port == board.port } ?? 0, 176) { [weak self] i in self?.edit { $0.port = ports[i].port } }
                link.append(
                    Row(title: tr("port"), note: tr(board.type == .diy ? "port_note" : "mixer_port_note"), control: Beside([list, iconPush("arrow.clockwise", tr("refresh")) { [weak self] in self?.look() }])))
            }
            if board.type == .diy {
                let bauds = popup(baudRates.map(String.init), baudRates.firstIndex(of: board.baud) ?? 0, 110) { [weak self] i in self?.edit { $0.baud = baudRates[i] } }
                let speeds = popup(Speed.allCases.map(\.title), Speed.allCases.firstIndex(of: board.speed) ?? 0, 200) { [weak self] i in self?.edit { $0.speed = Speed.allCases[i] } }
                link += [Row(title: tr("baud_rate"), note: tr("baud_note"), control: bauds), Row(title: tr("speed"), note: tr("speed_note"), control: speeds)]
            }

            var controls = [
                Row(
                    title: counts.isEmpty ? tr("board.empty") : counts, note: tr(smc ? "add.type_note.smc" : "calibrate.note"),
                    control: smc || board.controls.isEmpty ? nil : push(tr("calibrate")) { [weak self] in self?.calibrate() })
            ]
            if smc {
                let pattern = tr("lights." + (board.lights.isEmpty ? "off" : board.lights))
                controls.append(Row(title: tr("lights"), note: tr("lights_note"), control: push(pattern, symbol: "lightbulb") { [weak self] in self?.go(.lights) }))
            }

            // Only for the kinds the board has, the note under the first.
            var curves: [Row] = []
            func curve(_ kind: ControlKind, _ title: String, _ field: WritableKeyPath<Board, Curve>) {
                guard board.controls.contains(where: { $0.kind == kind }) else { return }
                let list = popup(Curve.allCases.map(\.title), Curve.allCases.firstIndex(of: board[keyPath: field]) ?? 0, 176) { [weak self] i in
                    self?.edit { $0[keyPath: field] = Curve.allCases[i] }
                }
                curves.append(Row(title: title, control: list))
            }
            curve(.fader, tr("list.faders"), \.faderCurve)
            curve(.knob, tr("knobs"), \.knobCurve)

            let taken = [board.next, board.previous] + board.profiles.map(\.shortcut)
            func keys(_ title: String, _ id: String, _ value: Shortcut?, _ set: @escaping (inout Board, Shortcut?) -> Void) -> Row {
                let done: (Shortcut?) -> Void = { [weak self] new in self?.edit { set(&$0, new) } }
                let field = shortcutField(id, value, width: 176, clashes: { new in taken.contains { $0?.sameKeys(new) == true && $0 != value } }, done)
                let (note, warn) = shortcutNote(id, value, board)
                return Row(title: title, note: note, warn: warn, control: field)
            }
            return Form([
                [
                    Group(
                        tr("board"),
                        [
                            Row(title: tr("name"), control: field(board.name, 230) { [weak self] name in self?.edit { $0.name = name } }),
                            Row(title: tr("device.type"), control: label(tr("device.type.\(board.type.rawValue)"), UI.body, .regular, UI.ink2)),
                            Row(title: tr("board.use"), note: tr("board.use_note"), control: toggle(board.enabled) { [weak self] on in self?.edit { $0.enabled = on } }),
                        ]),
                    Group(tr("connection"), link),
                ],
                [Group(tr("board.controls"), controls)] + (curves.isEmpty ? [] : [Group(tr("curve"), note: tr("curve_note"), curves)]) + [
                    Group(
                        tr("board.switching"),
                        [keys(tr("next_profile"), "next", board.next) { $0.next = $1 }, keys(tr("previous_profile"), "previous", board.previous) { $0.previous = $1 }]),
                    Group(
                        tr("board.remove"), [Row(title: tr("device.remove_info"), control: push(tr("device.remove") + "…", .danger) { [weak self] in self?.removeBoard() })]),
                ],
            ])
        }

        func shortcutField(
            _ id: String, _ value: Shortcut?, width: CGFloat, clashes: @escaping (Shortcut) -> Bool, _ done: @escaping (Shortcut?) -> Void
        ) -> Keys {
            let listening = recording?.id == id
            return Keys(
                listening ? .listening : value.map { .set($0.label) } ?? .empty, refused: listening && recording?.refused != nil, width: width,
                remove: { [weak self] in
                    self?.stopRecording()
                    done(nil)
                }
            ) { [weak self] in self?.record(id, clashes: clashes, done) }
        }

        // Why a shortcut was refused, or which other boards it switches too.
        func shortcutNote(_ id: String, _ value: Shortcut?, _ board: Board) -> (String, warn: Bool) {
            if recording?.id == id { return (recording?.refused ?? "", true) }
            let others = alsoUsedBy(value, besides: board.id, in: setup.boards)
            return (others.isEmpty ? "" : tr("shortcut.also_used", ["names": others.joined(separator: ", ")]), false)
        }

        // Beside the profile's row: its name, its shortcut, and what is done with it less often.
        func card(_ board: Board, _ profile: Int, isNew: Bool) -> Box {
            let value = board.profiles[profile].shortcut
            let nameLabel = text(tr("name"), UI.body, .medium), keysLabel = text(tr("shortcut"), UI.body, .medium)
            let name = field(board.profiles[profile].name, 204, hint: tr("profile_n", ["n": profile + 1])) { [weak self] in self?.name(profile, $0) }
            name.setAccessibilityLabel(tr("name"))
            let others = [board.next, board.previous] + board.profiles.indices.filter { $0 != profile }.map { board.profiles[$0].shortcut }
            let keys = shortcutField("profile", value, width: 204, clashes: { new in others.contains { $0?.sameKeys(new) == true } }) { [weak self] new in
                self?.edit { if $0.profiles.indices.contains(profile) { $0.profiles[profile].shortcut = new } }
            }
            let (told, warn) = shortcutNote("profile", value, board)
            let listening = recording?.id == "profile"
            let note = text(told.isEmpty ? tr(listening ? "shortcut_tip" : "profile.shortcut_note") : told, UI.small, .regular, warn && !told.isEmpty ? UI.warn : UI.ink2, lines: 3)
            let importing = push(tr("profile.import"), .bare, symbol: "square.and.arrow.down") { [weak self] in self?.importProfile(over: profile) }
            let exporting = push(tr("profile.export"), .bare, symbol: "square.and.arrow.up") { [weak self] in self?.exportProfile(profile) }
            let remove = push(tr("remove_profile"), .bare, symbol: "trash", enabled: board.profiles.count > 1) { [weak self] in self?.removeProfile(profile) }
            let actions = isNew ? [importing] : [exporting, remove]
            let box = Box(UI.panel, [nameLabel, name, keysLabel, keys, note] + actions) { size in
                nameLabel.set(18, 24, 90, 18)
                name.set(size.width - 222, 18, 204, name.frame.height)
                keysLabel.set(18, 67, 90, 18)
                keys.set(size.width - 222, 60, 204, 32)
                let h = note.height(at: 202)
                note.set(size.width - 221, 97, 202, h)
                var y = 97 + h + 25
                for action in actions {
                    action.set(6, y, action.frame.width, 32)
                    y += 34
                }
            }
            let h = note.height(at: 202)
            box.paint = { r in fill(NSRect(x: 18, y: 97 + h + 16, width: r.width - 36, height: 1), 0, UI.line) }
            box.frame.size = NSSize(width: 352, height: 97 + h + 25 + CGFloat(actions.count) * 34 + 10)
            return box
        }

        func generalPage() -> Form {
            let setup = setup, shownIcon = !setup.hideIcon
            let icons = Box(
                IconStyle.allCases.map { style in
                    let choice = Choice(
                        style.title, on: setup.icon == style && shownIcon, picture: 30,
                        { r in
                            let image = style == .app ? makeAppIcon(side: 30, scale: 2) : tinted(makeIcon(style, parked: false, side: 30), UI.ink)
                            putImage(image, 30, at: NSPoint(x: r.midX, y: r.midY), alpha: shownIcon ? 1 : 0.4)
                        }
                    ) { [weak self] in self?.change { $0.icon = style } }
                    choice.isEnabled = shownIcon
                    return choice
                }, place: { _ in })
            for (i, choice) in icons.subviews.enumerated() { choice.set(CGFloat(i) * 156, 0, 146, 84) }
            icons.frame.size = NSSize(width: 458, height: 84)
            let languages = popup(Language.allCases.map { $0.flag + "  " + $0.name }, Language.allCases.firstIndex(of: .current) ?? 0, 176) { [weak self] i in
                self?.speak(Language.allCases[i])
            }
            var app = [
                Row(title: tr("language"), control: languages),
                Row(
                    title: tr("login"),
                    control: toggle(reach.login, enabled: reach.canLogin) { [weak self] _ in
                        menuBar?.toggleLogin(); self?.look(); self?.needsRefresh()
                    }),
            ]
            app.append(Row(title: tr("usage_data"), note: tr("usage_data_note"), control: toggle(sendsUsageData()) { setUsageData($0) }))
            if let state = reach.m1ddc { app.append(Row(title: "m1ddc", note: tr("m1ddc.note"), control: m1ddcState(state))) }
            return Form([
                [
                    Group(tr("general.app"), app),
                    Group(
                        tr("general.menu_bar"),
                        [
                            Row(title: tr("show_icon"), note: tr("hide_icon_note"), control: toggle(shownIcon) { [weak self] on in self?.change { $0.hideIcon = !on } }),
                            Row(title: tr("show_name"), control: toggle(setup.showName, enabled: shownIcon) { [weak self] on in self?.change { $0.showName = on } }),
                            Row(
                                title: tr("profile_list"), note: tr("profile_list.note"),
                                control: toggle(setup.showProfiles, enabled: shownIcon) { [weak self] on in self?.change { $0.showProfiles = on } }),
                            Row(title: tr("icon"), below: icons),
                        ]),
                ]
            ])
        }

        // Whether m1ddc, which external screens need, is there and works, with what installs it, or again where it fails.
        private func m1ddcState(_ state: Reach.M1ddc) -> NSView {
            guard state != .installed else { return status(tr("m1ddc.installed"), UI.good) }
            let words = tr(m1ddcAsked ? "m1ddc.refresh" : state == .broken ? "m1ddc.reinstall" : "m1ddc.install")
            return Beside(
                [
                    status(tr(state == .broken ? "m1ddc.broken" : "m1ddc.missing"), UI.warn), push(words) { [weak self] in self?.installM1ddc() },
                    linkPush("GitHub", .bare, "https://github.com/waydabber/m1ddc"),
                ], gap: 12)
        }

        // Asked whenever the window looks. A path found here also reaches writeDDC, so screens work without restarting TheeJ.
        func checkM1ddc() {
            guard isAppleSilicon else { return }
            let path = findM1ddc()
            ddcQueue.async { [weak self] in
                m1ddcPath = path
                let state: Reach.M1ddc = path == nil ? .missing : runM1ddc(path!, ["display", "list"]) ? .installed : .broken
                DispatchQueue.main.async {
                    guard let self, self.reach.m1ddc != state else { return }
                    if state == .installed { self.m1ddcAsked = false }
                    self.reach.m1ddc = state
                    self.needsRefresh()
                }
            }
        }

        // A .command file opens in Terminal and runs there, with no Automation permission to ask for. Its last line opens TheeJ
        // again, which looks once brew is done.
        private func installM1ddc() {
            guard !m1ddcAsked else { return look() }
            let script = FileManager.default.temporaryDirectory.appendingPathComponent("install-m1ddc.command")
            // An upgrade does nothing to a copy that is already the newest, so one that still fails is reinstalled.
            let brew =
                reach.m1ddc == .broken ? "brew upgrade m1ddc && { m1ddc display list >/dev/null || brew reinstall m1ddc; }" : "brew install m1ddc"
            let text = """
                #!/bin/zsh
                export PATH="/opt/homebrew/bin:$PATH"
                echo '$ \(brew)'
                command -v brew >/dev/null || { echo 'Homebrew is needed first: https://brew.sh'; exit 1; }
                \(brew) && open -b \(Bundle.main.bundleIdentifier ?? "com.zolfer.theej")

                """
            guard (try? text.write(to: script, atomically: true, encoding: .utf8)) != nil,
                (try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)) != nil,
                NSWorkspace.shared.open(script)
            else { return NSSound.beep() }
            m1ddcAsked = true
            needsRefresh()
        }

        // The same lines, sizes and buttons as in the owner's other apps.
        func aboutPage(version: String = appVersion) -> Box {
            func link(_ words: String, _ url: String, _ size: CGFloat = UI.body) -> WebLink { WebLink(words, url, size) }
            func line() -> Box {
                let line = Box(.separatorColor)
                line.frame.size = NSSize(width: 420, height: 1)
                return line
            }
            let icon = Box([]) { _ in }
            icon.paint = { r in putImage(makeAppIcon(side: 96, scale: 2), 96, at: NSPoint(x: r.midX, y: r.midY)) }
            icon.frame.size = NSSize(width: 96, height: 96)
            let new = UpdateProgress.underway == nil ? availableUpdate() : nil
            let check = systemPush(
                new.map { tr("install_now", ["version": $0]) } ?? tr("check"), lead: new != nil,
                enabled: menuBar?.checking != true && UpdateProgress.underway == nil
            ) { menuBar?.checkNow() }
            let coffee = systemPush(tr("coffee")) { visit("https://buymeacoffee.com/zolfer") }
            coffee.toolTip = "https://buymeacoffee.com/zolfer"
            // Once a beta has run here, whatever runs now.
            let offersBetas = prefs.object(forKey: "checkBetas") != nil
            var views: [(NSView, CGFloat)] = [
                (icon, 12), (label(appName, 16, .bold), 10),
                (Beside([label(tr("made_by"), UI.small), link("Zolfer Figueiredo", "https://zolfer.com/", UI.small)], gap: 1), 10),
                (label(tr("version", ["version": version])), new != nil ? 4 : offersBetas ? 10 : 16),
            ]
            if new != nil { views.append((label(tr("update_available"), UI.body, .regular, UI.ink2), offersBetas ? 10 : 16)) }
            if offersBetas {
                let betas = toggle(checksBetas(prefs)) { [weak self] on in
                    prefs.set(on, forKey: "checkBetas")
                    prefs.removeObject(forKey: "availableVersion")  // a beta found while it was on isn't offered once it is off
                    self?.needsRefresh()
                }
                betas.controlSize = .mini
                betas.layoutSubtreeIfNeeded()  // until then it gives the regular size
                betas.frame.size = betas.fittingSize
                betas.setAccessibilityLabel(tr("check_betas"))
                views.append((Beside([label(tr("check_betas")), betas], gap: 6), 16))
            }
            views += [
                (check, 16), (line(), 16),
                (link(tr("website"), "https://theej.zolfer.com/"), 10), (label(tr("liked")), 8), (coffee, 16), (line(), 16),
                (Beside([label(tr("on_windows")), link("WeeJ", "https://weej.zolfer.com/")], gap: 1), 10),
                (Beside([label(tr("inspired_by")), link("deej", "https://github.com/omriharel/deej")], gap: 1), 0),
            ]
            let height = views.map { $0.0.frame.height + $0.1 }.reduce(0, +)
            return Box(views.map(\.0)) { [views] size in
                var y = max((size.height - height) / 2 - 20, 12)
                for (view, gap) in views {
                    view.setFrameOrigin(NSPoint(x: ((size.width - view.frame.width) / 2).rounded(), y: y.rounded()))
                    y += view.frame.height + gap
                }
            }
        }

        // MARK: First run

        // Before there is a board: how many there are. They are then added one after another.
        func countPage() -> Box {
            let title = text(tr("setup.title"), UI.huge, .bold, align: .center)
            let note = text(tr("setup.note"), UI.title, .regular, UI.ink2, lines: 2, align: .center)
            let keys = (1...4).map { n in
                CountKey(n) { [weak self] in
                    Desk.toSetUp = (n, 0)
                    self?.addBoard()
                }
            }
            return Box([title, note] + keys) { size in
                let side: CGFloat = 136, gap: CGFloat = 12
                var y = (size.height - 42 - 50 - side - 60) / 2
                title.set(0, y, size.width, 42)
                note.set((size.width - 520) / 2, y + 54, 520, 44)
                y += 54 + 44 + 28
                for (i, key) in keys.enumerated() { key.set((size.width - side * 4 - gap * 3) / 2 + (side + gap) * CGFloat(i), y, side, side) }
            }
        }
    }

    func visit(_ url: String) { NSWorkspace.shared.open(URL(string: url)!) }

    func linkPush(_ words: String, _ kind: Push.Kind, _ url: String) -> Push {
        let button = push(words, kind) { visit(url) }
        button.toolTip = url
        return button
    }

    func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        guard image.isTemplate else { return image }
        return NSImage(size: image.size, flipped: false) { r in
            image.draw(in: r)
            color.setFill()
            r.fill(using: .sourceAtop)
            return true
        }
    }

    // Words that lead to a page, which their tooltip names.
    final class WebLink: Press {
        convenience init(_ words: String, _ url: String, _ size: CGFloat) {
            self.init(words) { visit(url) }
            toolTip = url
            setAccessibilityRole(.link)
            let words = label(words, size, .regular, .linkColor)
            frame.size = words.frame.size
            addSubview(words)
        }

        override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    }

    final class CountKey: Press {
        private var n = 1
        override var ring: CGFloat { UI.r3 }

        convenience init(_ n: Int, _ run: @escaping () -> Void) {
            self.init("\(n)", run)
            self.n = n
            toolTip = nil
        }

        override func draw(_ dirty: NSRect) {
            let r = bounds.insetBy(dx: 6, dy: 6)
            cap(rounded(r, UI.r3))
            put("\(n)", UI.font(48, .bold), UI.mark, r, .center, middle: true)
        }
    }

    // The first window a new install shows: the language, on the Mac's own to begin with. The page speaks the one picked, which
    // Continue saves. Returns once it is.
    func askLanguage() {
        let window = largeWindow()
        var picked = Language.current
        var page: Box?
        func show() {
            let new = languagePage(
                picked,
                pick: {
                    picked = $0
                    show()
                }, done: { NSApp.stopModal() })
            if let page, patch(page, with: new) { return }
            page = new
            window.contentView = Box([new]) { size in new.set(0, 52, size.width, size.height - 52) }
        }
        show()
        window.center()
        let closed = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: nil) { _ in NSApp.stopModal() }
        present(window)
        NSApp.runModal(for: window)
        NotificationCenter.default.removeObserver(closed)
        window.orderOut(nil)
        prefs.set(picked.rawValue, forKey: "language")
    }

    func languagePage(_ picked: Language, pick: @escaping (Language) -> Void = { _ in }, done: @escaping () -> Void = {}) -> Box {
        let title = text(tr("choose_language", in: picked), UI.huge, .bold, align: .center)
        let note = text(tr("language_note", in: picked), UI.body, .regular, UI.ink2, align: .center)
        // Each language is named in itself, so it can always be found.
        let tiles = Language.allCases.map { language in
            Choice(
                language.name, on: language == picked, picture: 30,
                { r in put(language.flag, .systemFont(ofSize: 26), .labelColor, NSRect(x: r.minX, y: r.minY - 2, width: r.width, height: 34), .center) }
            ) { pick(language) }
        }
        let go = push(tr("continue", in: picked), .lead, done)
        go.keyEquivalent = "\r"
        return Box([title, note, go] + tiles) { size in
            let w: CGFloat = 168, h: CGFloat = 96, gap: CGFloat = 12
            let left = (size.width - w * 4 - gap * 3) / 2
            var y = (size.height - 60 - h * 3 - gap * 2 - 100) / 2
            title.set(0, y, size.width, 42)
            y += 66
            for (i, tile) in tiles.enumerated() { tile.set(left + (w + gap) * CGFloat(i % 4), y + (h + gap) * CGFloat(i / 4), w, h) }
            y += h * 3 + gap * 2 + 24
            note.set(0, y, size.width, 18)
            go.set((size.width - 160) / 2, y + 36, 160, 40)
        }
    }
#endif
