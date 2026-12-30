#if canImport(AppKit)
    import AppKit
    import ScreenCaptureKit

    // The window with two made-up boards, a DIY one and an SMC-Mixer, dark and light, written as the README's PNGs. No board is
    // read and nothing is saved: pretending is on.
    func takeScreenshots(into dir: URL) -> Never {
        // The argument domain is never written to disk. WhenScrolling hides the scroll bars a connected mouse would show.
        UserDefaults.standard.setVolatileDomain(
            ["language": "en", "AppleShowScrollBars": "WhenScrolling", "thinSidebar": false], forName: UserDefaults.argumentDomain)
        let music = "com.apple.Music", safari = "com.apple.Safari", facetime = "com.apple.FaceTime"
        var board = Board.make(id: nextBoardID(0), name: "Desk", type: .diy, knobs: 5, faders: 5, buttons: 5, profileName: tr("default_profile"))
        for index in board.controls.indices { board.controls[index].input = index }
        board.profiles[0].jobs = board.fitted([
            [.master], [.microphone], [.nightShift], [.zoom], [.builtinKeyboard],
            [.app(music)], [.app(facetime)], [.app(safari)], [.builtinBrightness, .brightness(0)], [.otherApps],
        ])
        board.profiles[0].buttons = [10: ["media.playpause"], 11: ["media.next"], 12: ["mute.mic"], 13: ["open:" + safari], 14: ["profile.next"]]
        board.profiles += [board.newProfile("Meeting"), board.newProfile("Movie night")]
        var mixer = Board.make(id: nextBoardID(1), name: "SMC-Mixer", type: .smc, profileName: tr("default_profile"))
        (mixer.port, mixer.lights) = ("SMC-Mixer Master", "wave")
        mixer.profiles[0].jobs = mixer.fitted([
            [.master], [.app(music)], [.app(safari)], [.app(facetime)], [.app("com.apple.podcasts")], [.app("com.apple.TV")], [.focusedApp], [.otherApps],
            [.builtinBrightness], [.brightness(0)], [.builtinContrast], [.nightShift], [.builtinKeyboard], [.zoom], [.microphone], [],
        ])
        mixer.profiles.append(mixer.newProfile("Recording"))
        var setup = Setup()
        (setup.boards, setup.added) = ([board, mixer], 2)
        shared.setSetup(setup)
        shared.setStatus(board.id, BoardStatus(connected: true, port: "/dev/cu.usbmodem1101"))
        shared.setStatus(mixer.id, BoardStatus(connected: true, port: mixer.port))
        let values = [
            board.id: [767, 409, 563, 0, 921, 818, 512, 665, 1023, 307] + Array(repeating: -1, count: 5),
            mixer.id: [716, 460, 614, 839, 358, 512, 921, 665, 737, 563, 102, 307, 409, 0, 798, 205],
        ]
        let desk = Desk()
        desk.reach = Reach(
            devices: [
                .master: "MacBook Air Speakers", .systemSounds: "MacBook Air Speakers", .microphone: "MacBook Air Microphone", .builtinBrightness: "MacBook Air",
                .builtinContrast: "MacBook Air", .brightness(0): "Studio Display", .contrast(0): "Studio Display",
            ], screens: 1, apps: [music, safari, facetime, "com.apple.podcasts", "com.apple.TV"])
        func show(_ id: String, _ page: Page, _ control: Int?) {
            desk.show(board: id)
            desk.go(page)
            desk.pick(control)
            desk.refresh()
            desk.show(Levels(values: values[id]!, lit: Set(lightFrame("wave", 0.6))), of: id)
        }
        // Read at 0% and at 100%, then knob A turned back to 0%: it asks for knob B.
        func calibrate() {
            show(board.id, .controls, nil)
            desk.calibrate()
            let frame = { (pot: Int) in board.controls.indices.map { board.controls[$0].kind == .button ? 0 : pot } }
            desk.feed(board.id, frame(0))
            desk.run?.next()
            desk.feed(board.id, frame(1023))
            desk.run?.next()
            desk.feed(board.id, [0] + frame(1023).dropFirst())
            desk.refresh()
        }
        Task { @MainActor in
            guard #available(macOS 14.4, *) else {
                fputs("--screenshots needs macOS 14.4 or later.\n", stderr)
                exit(1)
            }
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                NSApplication.shared.setActivationPolicy(.regular)
                for (look, suffix) in [(NSAppearance.Name.aqua, "-light"), (.darkAqua, "")] {
                    NSApp.appearance = NSAppearance(named: look)
                    for (name, show) in [
                        ("board", { show(board.id, .controls, 5) }), ("mixer", { show(mixer.id, .controls, 1) }), ("lights", { show(mixer.id, .lights, 1) }),
                        ("settings", { show(board.id, .settings, 5) }), ("calibration", calibrate),
                    ] {
                        show()
                        present(desk.window)
                        // NSApp.activate() is refused while another app is in use, and an inactive window draws grey. The
                        // deprecated call still takes focus; by selector, as its warning would fail CI.
                        NSApp.perform(NSSelectorFromString("activateIgnoringOtherApps:"), with: true)
                        try await Task.sleep(for: .seconds(1.5))
                        try await save(desk.window, as: "theej-\(name)\(suffix).png", in: dir)
                        desk.endRun()
                    }
                }
                exit(0)
            } catch {
                fputs("Screenshots failed: \(error)\n", stderr)
                exit(1)
            }
        }
        NSApplication.shared.run()
        exit(0)
    }

    @available(macOS 14.4, *)
    @MainActor
    private func save(_ window: NSWindow, as name: String, in dir: URL) async throws {
        let file = dir.appendingPathComponent(name)
        try NSBitmapImageRep(cgImage: try await capture(window)).representation(using: .png, properties: [:])!.write(to: file)
        print(file.path)
    }

    // currentProcess needs no Screen Recording permission, since it only reaches this app's own windows.
    @available(macOS 14.4, *)
    @MainActor
    private func capture(_ window: NSWindow) async throws -> CGImage {
        let content = try await SCShareableContent.currentProcess
        guard let shown = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let config = SCStreamConfiguration()
        config.width = Int(shown.frame.width * window.backingScaleFactor)
        config.height = Int(shown.frame.height * window.backingScaleFactor)
        config.ignoreShadowsSingleWindow = true
        config.showsCursor = false
        return try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: shown),
            configuration: config)
    }
#endif
