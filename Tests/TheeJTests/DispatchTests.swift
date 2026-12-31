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
