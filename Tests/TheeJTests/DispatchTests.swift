import Foundation
import Testing
@testable import TheeJ

// A burst of movement lands as one write carrying the last value. It waits for that write rather than for a
// fixed time, which a busy CI runner can outlast; an earlier one not cancelled would have run before it.
@Test func debounceKeepsTheLastValue() {
    var landed: [Int] = []
    let queue = DispatchQueue(label: "debounce")
    let last = DispatchSemaphore(value: 0)
    for v in 1...3 {
        debounce(.brightness(0), on: queue, after: 0.05) {
            landed.append(v); if v == 3 { last.signal() }
        }
    }
    #expect(last.wait(timeout: .now() + 5) == .success)
    queue.sync {}
    #expect(landed == [3])
}

// Each speed waits less than the one before it, and none less than a wiper dropout lasts.
@Test func speedsStayAboveTheWiperDropout() {
    let settles = Speed.allCases.map(\.settle)
    #expect(settles == settles.sorted(by: >))
    #expect(settles.allSatisfy { $0 > 0.11 })
}

// Ends stay ends, half way is 24%, and position is level the other way round.
@Test func aLogarithmicVolumeIsQuieterUntilTheEnd() {
    let curve = Curve.logarithmic
    #expect(curve.level(0) == 0 && curve.level(1) == 1 && percent(curve.level(0.5)) == 24)
    for step in 0...100 {
        let position = Float32(step) / 100
        #expect(abs(curve.position(curve.level(position)) - position) < 0.0001)
        #expect(Curve.linear.level(position) == position && Curve.linear.position(position) == position)
    }
}

@Test func onlyVolumesFollowACurve() {
    let volumes: [Target] = [.master, .microphone, .systemSounds, .app("a.b"), .focusedApp, .otherApps]
    let others: [Target] = [
        .builtinBrightness, .builtinContrast, .nightShift, .brightness(0), .contrast(1), .builtinKeyboard, .externalKeyboard, .zoom,
    ]
    #expect(volumes.allSatisfy { Curve.logarithmic.on($0) == .logarithmic })
    #expect(others.allSatisfy { Curve.logarithmic.on($0) == .linear })
}

// A board saved before the curves, or with one this version doesn't know, starts with its type's own.
@Test func curvesStartAsTheBoardsTypeHasThem() throws {
    let saved = #"[{"id":"d1","type":"diy"},{"id":"d2","type":"smc","knobCurve":"bogus"},{"id":"d3","type":"midi","faderCurve":"logarithmic"}]"#
    let boards = try JSONDecoder().decode([Board].self, from: Data(saved.utf8))
    #expect(boards.map(\.faderCurve) == [.linear, .logarithmic, .logarithmic])
    #expect(boards.map(\.knobCurve) == [.linear, .logarithmic, .linear])
}

// A knob of a MIDI board only sends steps, so until it is turned it shows where its job is, or nothing where that can't be read.
// A fader stands somewhere it hasn't said yet, whatever its job does.
@Test func aKnobNotTurnedYetShowsItsJobsLevel() {
    var board = Board.make(id: "d1", name: "SMC", type: .smc, profileName: "Default")
    let knobs = board.controls.indices.filter { board.controls[$0].input.map(MixerState.knobs.contains) == true }
    let fader = board.controls.firstIndex { $0.kind == .fader }!
    board.profiles[0].jobs = Array(repeating: [], count: board.controls.count)
    for control in [knobs[0], fader] { board.profiles[0].jobs[control] = [.app("test.never.set")] }  // so at its own 100%
    for control in knobs[1...2] { board.profiles[0].jobs[control] = [.contrast(0)] }
    let state = BoardState()
    state.lastApplied[knobs[2]] = 0.4
    var shown = shownLevels(board, state)
    #expect([knobs[0], knobs[1], knobs[2], fader].map { shown[$0] } == [1023, -1, 409, -1])
    state.live = Array(repeating: -1, count: board.controls.count)
    state.live[knobs[0]] = 200
    shown = shownLevels(board, state)
    #expect(shown[knobs[0]] == 200 && shown[knobs[2]] == 409)
}
