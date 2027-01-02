#if canImport(AppKit)
    import AppKit

    // Absolute path because launchd does not put homebrew on PATH. The PATH lookup is only a
    // courtesy for odd install locations.
    func findM1ddc() -> String? {
        for path in ["/opt/homebrew/bin/m1ddc", "/usr/local/bin/m1ddc"]
        where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        let which = Process()
        which.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        which.arguments = ["which", "m1ddc"]
        let pipe = Pipe()
        which.standardOutput = pipe
        which.standardError = FileHandle.nullDevice
        guard (try? which.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        which.waitUntilExit()
        let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    // Only ever changed on ddcQueue once running, where writeDDC reads it, so an install shows up without a restart.
    var m1ddcPath = findM1ddc()

    // Asks the hardware, not the running slice, so it is true under Rosetta too.
    let isAppleSilicon: Bool = {
        var arm: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &arm, &size, nil, 0) == 0 && arm == 1
    }()

    // The uuid is what m1ddc addresses a monitor by; the id is what the HUD needs to pick a screen.
    struct Display {
        let id: CGDirectDisplayID
        let uuid: String
        let x: CGFloat
        let builtin: Bool
    }

    // Split out from activeDisplays() so the ordering rule is testable without hardware. The
    // built-in is dropped rather than sorted: it sits at a negative x on this machine, so
    // leaving it in would silently make it "screen 1".
    func orderExternals(_ displays: [Display]) -> [Display] {
        displays.filter { !$0.builtin }.sorted { $0.x < $1.x }
    }

    // Re-read on every use rather than cached with a reconfiguration callback: this is a handful
    // of microseconds, and it means unplugging or rearranging monitors just works with no callback
    // machinery.
    func activeDisplays() -> [Display] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return [] }
        return ids[0..<Int(count)].compactMap { id -> Display? in
            guard let cf = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                let uuid = CFUUIDCreateString(nil, cf) as String?
            else { return nil }
            return Display(
                id: id, uuid: uuid, x: CGDisplayBounds(id).origin.x,
                builtin: CGDisplayIsBuiltin(id) != 0)
        }
    }

    func externalDisplays() -> [Display] { orderExternals(activeDisplays()) }

    func builtinDisplayID() -> CGDirectDisplayID? { activeDisplays().first { $0.builtin }?.id }

    // The display the pointer is on, or the main one, the display with the menu bar, if it is on none.
    func pointerDisplayID() -> CGDirectDisplayID {
        var display: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard let pointer = CGEvent(source: nil)?.location,
            CGGetDisplaysWithPoint(pointer, 1, &display, &count) == .success, count > 0
        else { return CGMainDisplayID() }
        return display
    }

    // Serial so two DDC writes never overlap. A write blocks for ~77ms, so it must never run on the
    // serial thread: lines would back up behind it and stall the volume knob too.
    let ddcQueue = DispatchQueue(label: "theej.ddc")

    // False too when m1ddc crashes, as 1.2 does on every command while a virtual screen is connected.
    func runM1ddc(_ path: String, _ arguments: [String]) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return false }
        task.waitUntilExit()
        return task.terminationStatus == 0
    }

    // Write only, never read back: these Dells answer every `get` with 0.
    func writeDDC(_ uuid: String, _ feature: String, _ value: Int) -> Bool {
        guard let m1ddc = m1ddcPath else { return false }
        return runM1ddc(m1ddc, ["display", uuid, "set", feature, String(value)])
    }

    func screen(_ id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == id }
    }

    // Shows over everything on every Space and lets clicks through. A non-activating panel, as macOS keeps any other window made
    // while TheeJ's own is open, and TheeJ so a regular app, off other apps' full screen, for as long as that window lives.
    func overlayWindow(_ frame: NSRect) -> NSWindow {
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.hidesOnDeactivate = false
        // Screen zoom leaves the cursor level alone, so the window stays where it is, at its own size, while a
        // knob zooms in. Seen on macOS 26: the screen saver and accessibility overlay levels zoom with the rest.
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.cursorWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.hasShadow = false
        return window
    }

    // ponytail: how black a screen gets at the bottom of the knob. Short of 1, so it can still be read.
    let maxShade: CGFloat = 0.85

    func shadeAlpha(_ scalar: Float32) -> CGFloat { (1 - CGFloat(min(1, max(0, scalar)))) * maxShade }

    // Moves a window to a space of TheeJ's own, over those macOS slides as an app goes in or out of full screen: a window on
    // those is gone for half a second each way. Level 10 is under the lock screen, at 300. nil on a macOS without these calls,
    // and the window then stays where it was.
    let keepOverSpaces: ((NSWindow) -> Void)? = {
        guard let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
            let connection = dlsym(sky, "SLSMainConnectionID"), let create = dlsym(sky, "SLSSpaceCreate"),
            let setLevel = dlsym(sky, "SLSSpaceSetAbsoluteLevel"), let show = dlsym(sky, "SLSShowSpaces"),
            let add = dlsym(sky, "SLSSpaceAddWindowsAndRemoveFromSpaces")
        else { return nil }
        let id = unsafeBitCast(connection, to: (@convention(c) () -> Int32).self)()
        let space = unsafeBitCast(create, to: (@convention(c) (Int32, Int, CFDictionary?) -> UInt64).self)(id, 1, nil)
        _ = unsafeBitCast(setLevel, to: (@convention(c) (Int32, UInt64, Int32) -> Int32).self)(id, space, 10)
        _ = unsafeBitCast(show, to: (@convention(c) (Int32, CFArray) -> Int32).self)(id, [space] as CFArray)
        let move = unsafeBitCast(add, to: (@convention(c) (Int32, UInt64, CFArray, Int32) -> Int32).self)
        return { _ = move(id, space, [$0.windowNumber] as CFArray, 7) }
    }()

    var shades: [String: NSWindow] = [:]  // main thread only, by display UUID, so a screen plugged back in gets its own

    // Brightness for a screen DDC can't reach, such as a virtual one: a black window over it. Not the gamma
    // table, which apps that stream a virtual screen never see. At 1 the window goes.
    func setShade(_ uuid: String, _ scalar: Float32) {
        let alpha = shadeAlpha(scalar)
        guard alpha > 0 else {
            shades.removeValue(forKey: uuid)?.orderOut(nil)
            return
        }
        let window = shades[uuid] ?? overlayWindow(.zero)
        window.backgroundColor = .black
        window.canHide = false  // or another app's Hide Others would brighten the screen
        window.alphaValue = alpha
        shades[uuid] = window
        placeShades()
    }

    // macOS moves the windows of an unplugged screen to another one, so each is hidden until its screen is back.
    func placeShades() {
        guard !shades.isEmpty else { return }
        let displays = activeDisplays()
        for (uuid, window) in shades {
            guard let display = displays.first(where: { $0.uuid == uuid }), let screen = screen(display.id) else {
                window.orderOut(nil)
                continue
            }
            window.setFrame(screen.frame, display: true)
            if !window.isVisible {
                window.orderFrontRegardless()
                keepOverSpaces?(window)
            }
        }
    }
#endif
