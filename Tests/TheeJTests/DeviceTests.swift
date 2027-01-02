import Testing
@testable import TheeJ

@Test func serialLines() {
    #expect(parse("7|1023|0\r") == [7, 1023, 0])
    #expect(parse("7||0") == nil && parse("1024") == nil)
}

#if canImport(AppKit)
    import AppKit
    import Carbon.HIToolbox

    // The built-in sits at a negative x. It must be dropped, not sorted to the front.
    @Test func externalsLeftToRightWithoutTheBuiltIn() {
        let fake = { (uuid: String, x: CGFloat, builtin: Bool) in Display(id: 0, uuid: uuid, x: x, builtin: builtin) }
        #expect(orderExternals([fake("R", 2560, false), fake("BUILTIN", -1470, true), fake("L", 0, false)]).map(\.uuid) == ["L", "R"])
        #expect(orderExternals([fake("BUILTIN", 0, true)]).isEmpty)
    }

    // A crash counts as a failure, which Settings offers to reinstall and brightness dims around.
    @Test func m1ddcFailsWhenItCrashes() {
        #expect(runM1ddc("/usr/bin/true", []))
        #expect(!runM1ddc("/bin/sh", ["-c", "kill -SEGV $$"]))
        #expect(!runM1ddc("/nowhere/m1ddc", []))
    }

    // Full brightness must leave no window, and the bottom of the knob must never black the screen out.
    @Test func shadeForAScreenWithoutDDC() {
        #expect(shadeAlpha(1) == 0)
        #expect(shadeAlpha(0) == maxShade && maxShade < 1)
        #expect(shadeAlpha(0.25) > shadeAlpha(0.75))
    }

    @Test func shortcutModifiersForCarbon() {
        #expect(carbonModifiers([.command, .shift]) == UInt32(cmdKey | shiftKey))
    }

    @Test func viaBacklightReports() {
        #expect(viaReports(1).map { Array($0.prefix(4)) } == [[7, 0x80, 255, 0], [7, 3, 1, 255]])
        #expect(viaReports(0.1).allSatisfy { $0.count == 32 })
    }

    // Any other kind, made while TheeJ's window is open, stays off other apps' full screen, which no test here can show.
    @MainActor @Test func theWindowsOverEverythingAreNonactivatingPanels() {
        let window = overlayWindow(.zero)
        #expect(window is NSPanel && window.styleMask.contains(.nonactivatingPanel) && !window.hidesOnDeactivate)
    }

    // Without these calls of macOS's own, a dimmed screen flashes as an app goes in or out of full screen.
    @MainActor @Test func aWindowCanBeKeptOverTheSpaces() { #expect(keepOverSpaces != nil) }
#endif
