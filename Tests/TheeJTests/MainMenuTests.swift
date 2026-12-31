#if canImport(AppKit)
    import AppKit
    import Testing
    @testable import TheeJ

    // Quitting stops every board, so no key in the main menu does it.
    @MainActor @Test func onlyQuitTheeJQuits() {
        let items = mainMenu(nil).items.flatMap { $0.submenu?.items ?? [] }
        let quit = items.filter { $0.action == #selector(MenuBar.quit) }
        #expect(quit.map(\.keyEquivalent) == [""])
        for key in ["w", "q"] {
            #expect(items.filter { $0.keyEquivalent == key }.map(\.action) == [#selector(NSWindow.performClose(_:))])
        }
    }
#endif
