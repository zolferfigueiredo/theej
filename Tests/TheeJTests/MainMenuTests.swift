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

    // Every tab gives the window its own title. Only an open window moves its buttons for it, so this one is, unseen.
    @MainActor @Test func aNewTitleLeavesTheWindowsButtonsInPlace() {
        let window = largeWindow()
        window.alphaValue = 0
        window.orderBack(nil)
        defer { window.close() }
        func places() -> [NSPoint] {
            window.layoutIfNeeded()
            return [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0)?.frame.origin }
        }
        window.title = "Desk"
        window.layoutIfNeeded()
        window.placeButtons()
        let before = places()
        window.title = "About"
        #expect(before.count == 3 && places() == before)
    }
#endif
