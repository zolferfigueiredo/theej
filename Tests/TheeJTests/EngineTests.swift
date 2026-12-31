#if canImport(AppKit)
    import CoreGraphics
    import Testing
    @testable import TheeJ

    // What the engine would have set, in place of this Mac's volume.
    private final class Recorder {
        var applied: [(jobs: [Target], scalar: Float32, curve: Curve, hud: Bool)] = []

        func apply(
            _ jobs: [Target], _ scalar: Float32, _ curve: Curve, _ settle: Double, _ shown: inout Set<CGDirectDisplayID>, _ hud: Bool
        ) {
            applied.append((jobs, scalar, curve, hud))
        }
    }

    // Each test has a board id of its own, since unmuteAll finds a board's state by it.
    private func desk(_ id: String) -> Board {
        var board = Board.make(id: id, name: "Desk", type: .diy, knobs: 2, profileName: "Default")
        board.controls[0].input = 0
        board.controls[1].input = 1
        board.profiles[0].jobs = [[.master], [.microphone]]
        return board
    }

    @Test func theFirstReadingIsOnlyABaselineAndUnknownValuesWait() {
        let recorder = Recorder()
        let state = BoardState()
        let board = desk("e1")
        handle([-1, 512], of: board, state, calibrating: false, apply: recorder.apply)
        #expect(recorder.applied.isEmpty)
        handle([-1, 700], of: board, state, calibrating: false, apply: recorder.apply)
        #expect(recorder.applied.map(\.jobs) == [[.microphone]])
        handle([-1, 703], of: board, state, calibrating: false, apply: recorder.apply)  // under 1%
        #expect(recorder.applied.count == 1)
    }

    @Test func aMuteHoldsTheControlAndUnmutingPutsItBack() {
        let recorder = Recorder()
        let state = BoardState()
        let board = desk("e2")
        handle([500, -1], of: board, state, calibrating: false, apply: recorder.apply)
        handle([1023, -1], of: board, state, calibrating: false, apply: recorder.apply)
        toggleMute(board, 0, key: 9, state, apply: recorder.apply)
        #expect(state.muted == [0])
        handle([0, -1], of: board, state, calibrating: false, apply: recorder.apply)
        toggleMute(board, 0, key: 9, state, apply: recorder.apply)
        // The move, the mute, then the fader's new place as it unmutes.
        #expect(recorder.applied.map(\.scalar) == [1, 0, 0] && state.muted.isEmpty)
    }

    @Test func unmutingEveryControlShowsNoHUD() {
        let recorder = Recorder()
        let state = BoardState()
        let board = desk("e3")
        boardStates[board.id] = state
        defer { boardStates[board.id] = nil }
        handle([500, -1], of: board, state, calibrating: false, apply: recorder.apply)
        handle([1023, -1], of: board, state, calibrating: false, apply: recorder.apply)
        toggleMute(board, 0, key: 9, state, apply: recorder.apply)
        unmuteAll(board, apply: recorder.apply)
        #expect(recorder.applied.last?.scalar == 1 && recorder.applied.last?.hud == false && state.muted.isEmpty)
    }

    // Faders and knobs each hand on their own curve, and the state keeps where they stand.
    @Test func eachKindFollowsItsOwnCurve() {
        let recorder = Recorder()
        let state = BoardState()
        var board = Board.make(id: "e5", name: "Desk", type: .diy, knobs: 1, faders: 1, profileName: "Default")
        (board.controls[0].input, board.controls[1].input, board.faderCurve) = (0, 1, .logarithmic)
        board.profiles[0].jobs = [[.master], [.app("a.b"), .zoom]]
        handle([0, 0], of: board, state, calibrating: false, apply: recorder.apply)
        handle([512, 512], of: board, state, calibrating: false, apply: recorder.apply)
        #expect(recorder.applied.map(\.curve) == [.linear, .logarithmic])
        #expect(abs(state.lastApplied[1]! - 0.5) < 0.001)
    }

    @Test func calibratingTracksWithoutApplying() {
        let recorder = Recorder()
        let state = BoardState()
        let board = desk("e4")
        handle([100, 100], of: board, state, calibrating: true, apply: recorder.apply)
        handle([900, 900], of: board, state, calibrating: true, apply: recorder.apply)
        #expect(recorder.applied.isEmpty && state.lastApplied[0] != nil)
    }

    // The fader positions an SMC-Mixer is sent, from which its LEDs blink, once messages came and knob 1 turned.
    private func sentToFaders(after messages: [UInt32]) async throws -> [UInt32] {
        var sent: [UInt32] = []
        let lights = Lights { sent.append($0) }
        engineQueue.sync {
            lights.connect(pattern: "")
            for message in messages { _ = lights.pass(message) }
            lights.knobTurned(0)
        }
        try await Task.sleep(for: .seconds(0.6))
        return engineQueue.sync { sent.filter { $0 & 0xF8 == 0xE0 } }
    }

    // A wrong position starts a blink that only moving the fader stops.
    @Test func aFaderNotHeardFromIsNeverSentAPosition() async throws {
        #expect(try await sentToFaders(after: []).isEmpty)
        #expect(try await sentToFaders(after: [0xE1 | 100 << 16]).isEmpty)
        // Knob 1 in CC mode, then a button in DAW mode: the fader may have moved in between.
        #expect(try await sentToFaders(after: [0xE0 | 100 << 16, 0xB0 | 30 << 8 | 5 << 16, 0x90 | 16 << 8 | 127 << 16]).isEmpty)
    }

    @Test func aBlinkStopsAtTheFadersLatestReading() async throws {
        #expect(try await sentToFaders(after: [0xE0 | 100 << 16]) == [0xE0, 0xE0 | 100 << 16])
        // The guard drops the second reading, as drift, but the mixer goes by it.
        #expect(try await sentToFaders(after: [0xE0 | 100 << 16, 0xE0 | 97 << 16]) == [0xE0, 0xE0 | 97 << 16])
    }
#endif
