import Foundation

struct BoardStatus: Equatable {
    var connected = false
    var busy = false  // its port is open in another app
    var port: String?

    // A port without a connection is one that does not open. set is whether the board has a port of its own to wait for.
    func link(_ board: Board, set: Bool) -> Link {
        !board.enabled ? .off : connected ? .connected : busy ? .busy : port != nil ? .failed : set ? .unplugged : .searching
    }
}

enum Link { case connected, searching, unplugged, busy, failed, off }

// A board's levels by control, -1 not read yet, and the lights of a mixer that are on.
struct Levels: Equatable {
    var values: [Int] = []
    var muted: Set<Int> = []
    var lit: Set<Int> = []
}

#if canImport(AppKit)
    import AppKit
    import CoreAudio
    import ServiceManagement

    // What the window shows of a board besides its setup.
    struct Live: Equatable {
        var link = Link.searching
        var port = ""
        var levels = Levels()
        var touched: Int?  // moved or pressed within the last second
        var blockedApps = false
        var missing: Set<String> = []
        var devices: [Target: String] = [:]
        var screens = 0

        // An app that is not on this Mac, or a screen that is not plugged in.
        func away(_ job: Target) -> Bool {
            switch job {
            case .app(let id): missing.contains(id)
            case .brightness(let n), .contrast(let n): n >= screens
            default: false
            }
        }
    }

    // How a board is doing, in a word or two and a colour.
    func linkWords(_ link: Link) -> (String, NSColor) {
        switch link {
        case .connected: (tr("status.connected"), UI.good)
        case .searching: (tr("link.searching"), UI.ink3)
        case .unplugged: (tr("link.unplugged"), UI.ink3)
        case .busy: (tr("link.busy"), UI.warn)
        case .failed: (tr("link.failed"), UI.warn)
        case .off: (tr("status.off"), UI.ink3)
        }
    }

    // What the window shows of this Mac, asked when it opens or comes to the front, and as screens or sound devices change.
    struct Reach: Equatable {
        enum M1ddc { case missing, broken, installed }

        var devices: [Target: String] = [:]  // what a job reaches: the output, the input, the screen
        var screens = 0  // external ones plugged in
        var blocked = false  // macOS has not allowed TheeJ to set app volumes
        var missing: Set<String> = []  // apps a profile names that are not on this Mac
        var apps: [String]?  // the ones to offer, by name; nil where macOS is too old for app volumes
        var ports: [String] = [], inputs: [String] = []
        var login = false, canLogin = false
        var m1ddc: M1ddc?  // nil until it is looked for, and on an Intel Mac, which it is not for

        static func now(_ setup: Setup, m1ddc: M1ddc?) -> Reach {
            var reach = Reach(m1ddc: m1ddc)
            func device(_ input: Bool) -> String? { defaultDevice(input: input).flatMap { readString($0, kAudioObjectPropertyName) } }
            reach.devices[.master] = device(false)
            reach.devices[.systemSounds] = device(false)
            reach.devices[.microphone] = device(true)
            let builtin = builtinDisplayID().flatMap(screen)?.localizedName
            (reach.devices[.builtinBrightness], reach.devices[.builtinContrast]) = (builtin, builtin)
            let externals = externalDisplays()
            for (n, display) in externals.enumerated() {
                let name = screen(display.id)?.localizedName
                (reach.devices[.brightness(n)], reach.devices[.contrast(n)]) = (name, name)
            }
            reach.screens = externals.count
            func installed(_ id: String) -> Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil }
            reach.missing = setup.apps.filter { !installed($0) }
            // Apps that make sound: the ones playing now, the well-known ones that are installed, and any a profile already
            // uses, so it can be taken away again. Other… picks any app.
            if #available(macOS 14.2, *) {
                reach.blocked = !audioCaptureAllowed()
                reach.apps = setup.apps.union(knownAudioApps.filter(installed)).union(appsPlayingSound()).subtracting([Bundle.main.bundleIdentifier ?? ""])
                    .sorted { appName($0).localizedStandardCompare(appName($1)) == .orderedAscending }
            }
            reach.ports = serialPorts()
            reach.inputs = MIDI.sources().map(\.name)
            // Registering from anywhere else (a build folder) would point the login item at a bundle that disappears.
            reach.login = SMAppService.mainApp.status == .enabled
            reach.canLogin = Bundle.main.bundlePath.hasPrefix("/Applications/")
            return reach
        }
    }

    // The open window names the Mac's sound output and input, so it looks again as one changes. Listened to from the first time it
    // opens: nothing runs until a device changes.
    let watchDevices: Void = {
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in menuBar?.desk?.look() }
        }
    }()
#endif
