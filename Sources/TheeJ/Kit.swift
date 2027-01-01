#if canImport(AppKit)
    import AppKit

    // A view that places its own parts from the top left. The window's parts are made anew on every change, and take()
    // puts what the new one shows into the one on screen. False when the two are not alike: then the new one replaces it.
    class Flat: NSView {
        override var isFlipped: Bool { true }
        func take(_ new: Flat) -> Bool { true }
    }

    // Puts what `new` shows into `old`, which so keeps the keyboard, VoiceOver's place, the pointer and its motion. A size
    // that `new` came with is taken too; one without is placed by the view it stands in.
    func patch(_ old: NSView, with new: NSView) -> Bool {
        guard type(of: old) == type(of: new) else { return false }
        let size = new.frame.size == .zero ? old.frame.size : new.frame.size
        (old.isHidden, old.identifier) = (new.isHidden, new.identifier)
        if let old = old as? NSControl, let new = new as? NSControl {
            if old.isEnabled != new.isEnabled { old.isEnabled = new.isEnabled }
            if let act = new.act {
                old.act = act
                old.setAccessibilityLabel(new.accessibilityLabel())
            }
        }
        switch (old, new) {
        case (let old as Press, let new as Press):
            old.take(new)
            old.setFrameSize(size)
            return true
        case (let old as NSTextField, let new as NSTextField):
            // What is being typed stays as it is.
            guard old.currentEditor() == nil else { return true }
            if old.stringValue != new.stringValue { old.stringValue = new.stringValue }
            (old.textColor, old.font, old.placeholderString) = (new.textColor, new.font, new.placeholderString)
            old.setFrameSize(size)
            return true
        case (let old as NSSwitch, let new as NSSwitch):
            if old.state != new.state { old.state = new.state }
            return true
        case (let old as NSPopUpButton, let new as NSPopUpButton):
            func shown(_ popup: NSPopUpButton) -> [String] { popup.itemArray.map { "\($0.title) \($0.representedObject ?? "")" } }
            let index = new.indexOfSelectedItem
            if shown(old) != shown(new), let menu = new.menu {
                new.menu = NSMenu()
                old.menu = menu
            }
            old.selectItem(at: index)
            return true
        // After Press and NSPopUpButton, which are NSButtons too.
        case (let old as NSButton, let new as NSButton):
            (old.title, old.bezelColor, old.toolTip) = (new.title, new.bezelColor, new.toolTip)
            old.setFrameSize(size)
            return true
        case (let old as NSScrollView, let new as NSScrollView):
            guard let from = old.documentView, let to = new.documentView, patch(from, with: to) else { return false }
            old.setFrameSize(size)
            return true
        case (let old as Flat, let new as Flat):
            guard old.take(new) else { return false }
            old.setFrameSize(size)
            old.needsDisplay = true
            return true
        default:
            return false
        }
    }

    // One part of a view, patched or replaced where it stands.
    func patch<T: NSView>(_ old: inout T, in box: NSView, with new: T) {
        guard !patch(old, with: new) else { return }
        new.frame = old.frame
        box.replaceSubview(old, with: new)
        old = new
    }

    // A list of parts, of which there can be more or fewer than before.
    func patch<T: NSView>(_ old: inout [T], in box: NSView, with new: [T]) {
        for (index, view) in new.enumerated() {
            if index < old.count { patch(&old[index], in: box, with: view) } else { box.addSubview(view); old.append(view) }
        }
        while old.count > new.count { old.removeLast().removeFromSuperview() }
    }

    // A plain box that places its own subviews whenever its size changes.
    final class Box: Flat {
        var color: NSColor?
        var radius: CGFloat = 0
        var border: NSColor?
        var topLine = false
        var paint: ((NSRect) -> Void)?
        private var place: (NSSize) -> Void = { _ in }

        convenience init(_ views: [NSView], place: @escaping (NSSize) -> Void) { self.init(nil, views, place: place) }

        convenience init(
            _ color: NSColor? = nil, radius: CGFloat = 0, border: NSColor? = nil, _ views: [NSView] = [],
            place: @escaping (NSSize) -> Void = { _ in }
        ) {
            self.init(frame: .zero)
            (self.color, self.radius, self.border, self.place) = (color, radius, border, place)
            views.forEach(addSubview)
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            place(size)
        }

        override func draw(_ dirty: NSRect) {
            if let color { fill(bounds, radius, color) }
            if let border { edge(bounds, radius, border) }
            if topLine { fill(NSRect(x: 0, y: 0, width: bounds.width, height: 1), 0, UI.line) }
            paint?(bounds)
        }

        // Its closures place and paint the views it has, so those only take what the new ones show.
        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Box, subviews.count == new.subviews.count else { return false }
            (color, border, paint) = (new.color, new.border, new.paint ?? paint)
            return zip(subviews, new.subviews).allSatisfy { patch($0, with: $1) }
        }
    }

    func text(
        _ string: String, _ size: CGFloat = UI.body, _ weight: NSFont.Weight = .regular, _ color: NSColor = UI.ink, lines: Int = 1,
        align: NSTextAlignment = .left
    ) -> NSTextField {
        let label = lines == 1 ? NSTextField(labelWithString: string) : NSTextField(wrappingLabelWithString: string)
        label.font = UI.font(size, weight)
        label.textColor = color
        label.alignment = align
        label.maximumNumberOfLines = lines
        label.isSelectable = false
        label.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        label.cell?.truncatesLastVisibleLine = true
        return label
    }

    extension NSView {
        // Text as tall as it needs at this width.
        func height(at width: CGFloat) -> CGFloat {
            guard let label = self as? NSTextField else { return fittingSize.height }
            return ceil(label.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)).height)
        }

        func set(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            frame = NSRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: height.rounded())
        }
    }

    // What one of the system's own controls or a menu's item does, as a closure that is given the sender.
    final class Act: NSObject {
        private let run: (Any?) -> Void
        init(_ run: @escaping (Any?) -> Void) { self.run = run }
        @objc func act(_ sender: Any?) { run(sender) }
    }

    private var actKey: UInt8 = 0

    extension NSControl {
        // A control does not keep its target alive, so it is kept beside it.
        var act: Act? {
            get { objc_getAssociatedObject(self, &actKey) as? Act }
            set {
                objc_setAssociatedObject(self, &actKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                (target, action) = (newValue, #selector(Act.act(_:)))
            }
        }
    }

    // A menu whose items run closures.
    extension NSMenu {
        convenience init(_ items: [(title: String, run: () -> Void)]) {
            self.init()
            for (title, run) in items {
                let item = NSMenuItem(title: title, action: #selector(Act.act(_:)), keyEquivalent: "")
                let act = Act { _ in run() }
                (item.target, item.representedObject) = (act, act)  // an item does not keep its target either
                addItem(item)
            }
        }
    }

    // A button the app draws. NSButton keeps the click, the keyboard, the focus ring and VoiceOver.
    class Press: NSButton {
        var run: () -> Void = {}
        var more: (() -> Void)?  // a right or Control-click
        var over = false { didSet { if over != oldValue { needsDisplay = true } } }
        var ring: CGFloat { UI.r1 }

        init(_ label: String, _ run: @escaping () -> Void = {}) {
            super.init(frame: .zero)
            isBordered = false
            title = ""
            setAccessibilityLabel(label)
            toolTip = label
            identifier = NSUserInterfaceItemIdentifier(label)
            self.run = run
            target = self
            action = #selector(pressed)
            setButtonType(.momentaryChange)
            focusRingType = .exterior
        }

        required init?(coder: NSCoder) { nil }

        func take(_ new: Press) {
            (run, more, toolTip, keyEquivalent) = (new.run, new.more, new.toolTip, new.keyEquivalent)
            setAccessibilityLabel(new.accessibilityLabel())
            setAccessibilityValue(new.accessibilityValue())
            needsDisplay = true
        }

        @objc func pressed() { run() }
        override var isFlipped: Bool { true }

        // A click can take the button itself out of the window.
        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control), let more { return more() }
            withExtendedLifetime(self) { super.mouseDown(with: event) }
        }

        override func rightMouseDown(with event: NSEvent) {
            if let more { more() } else { super.rightMouseDown(with: event) }
        }

        override func accessibilityPerformShowMenu() -> Bool {
            more?()
            return more != nil
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp], owner: self))
            // Moved or made under a pointer that rests, it gets no event.
            if let window, window.isVisible, NSApp.isActive { over = bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) }
        }
        override func mouseEntered(with event: NSEvent) { over = true }
        override func mouseExited(with event: NSEvent) { over = false }
        override var focusRingMaskBounds: NSRect { bounds }
        override func drawFocusRingMask() { rounded(bounds, ring).fill() }
    }

    // The app's buttons: one that leads, the others quiet. 32 pt tall, 40 when it stands alone.
    final class Push: Press {
        enum Kind { case lead, plain, danger, bare }
        var kind = Kind.plain
        var label = ""
        var symbolName: String?
        var size: CGFloat = UI.body
        var ground: NSColor?  // where it stands beside other things of that colour

        convenience init(_ label: String, _ kind: Kind = .plain, symbol: String? = nil, _ run: @escaping () -> Void = {}) {
            self.init(label, run)
            (self.label, self.kind, symbolName) = (label, kind, symbol)
            toolTip = nil
        }

        // One that is only a symbol, and says its words to VoiceOver and in its tooltip.
        convenience init(symbol: String, _ words: String, _ kind: Kind = .plain, _ run: @escaping () -> Void = {}) {
            self.init(words, run)
            (self.kind, symbolName) = (kind, symbol)
        }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? Push else { return }
            (kind, label, symbolName, size, ground) = (new.kind, new.label, new.symbolName, new.size, new.ground)
        }

        override var ring: CGFloat { bounds.height / 2 }
        override var intrinsicContentSize: NSSize {
            let icon: CGFloat = symbolName == nil ? 0 : label.isEmpty ? 0 : 20
            let words = label.isEmpty ? 0 : measure(label, UI.font(size, .medium)).width
            return NSSize(width: label.isEmpty ? 32 : words + icon + (kind == .bare ? 16 : 32), height: 32)
        }

        override func draw(_ dirty: NSRect) {
            let r = bounds
            let ink: NSColor
            switch kind {
            case .lead:
                fill(r, r.height / 2, isEnabled ? UI.pick : UI.ink.withAlphaComponent(0.10))
                ink = isEnabled ? .white : UI.ink3
            case .plain, .danger:
                // A tint, not a colour of its own, so it shows on a tile as well as on the window.
                fill(r, r.height / 2, over && isEnabled ? UI.ink.withAlphaComponent(0.17) : ground ?? UI.ink.withAlphaComponent(0.10))
                ink = !isEnabled ? UI.ink3 : kind == .danger ? .systemRed : UI.ink
            case .bare:
                if over, isEnabled { fill(r, r.height / 2, UI.tile) }
                ink = isEnabled ? UI.ink : UI.ink3
            }
            let font = UI.font(size, .medium)
            let words = measure(label, font).width
            var x = r.midX - (words + (symbolName != nil && !label.isEmpty ? 20 : 0)) / 2
            if let symbolName {
                putSymbol(symbolName, size, ink, at: NSPoint(x: label.isEmpty ? r.midX : x + 7, y: r.midY))
                if !label.isEmpty { x += 20 }
            }
            put(label, font, ink, NSRect(x: x, y: 0, width: words + 2, height: r.height), middle: true)
        }
    }

    // Words to choose one of: a board's pages in the head, the library's groups in the drawer.
    final class Tabs: Flat {
        private var tabs: [Tab]
        private let height: CGFloat
        var pad: CGFloat = 14 { didSet { if pad != oldValue { layoutTabs() } } }
        var selected: Int { tabs.firstIndex(where: \.on) ?? -1 }

        init(
            _ titles: [String], selected: Int = 0, counts: [Int] = [], symbols: [String] = [], height: CGFloat = 32, inBar: Bool = false,
            _ pick: @escaping (Int) -> Void = { _ in }
        ) {
            tabs = titles.enumerated().map { i, title in
                let tab = Tab(title) { pick(i) }
                (tab.words, tab.on, tab.inBar, tab.dotted) = (title, i == selected, inBar, counts.indices.contains(i) && counts[i] > 0)
                tab.toolTip = symbols.isEmpty ? nil : title
                if symbols.indices.contains(i) { tab.symbolName = symbols[i] }
                tab.setAccessibilityRole(.radioButton)
                tab.setAccessibilityValue(i == selected)
                return tab
            }
            self.height = height
            super.init(frame: .zero)
            tabs.forEach(addSubview)
            setAccessibilityRole(.radioGroup)
            layoutTabs()
            frame.size = intrinsicContentSize
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Tabs else { return false }
            patch(&tabs, in: self, with: new.tabs)
            layoutTabs()
            return true
        }

        private func layoutTabs() {
            var x: CGFloat = 0
            for tab in tabs {
                tab.pad = pad
                tab.set(x, 0, tab.wide, height)
                x += tab.wide
            }
        }

        override var intrinsicContentSize: NSSize { NSSize(width: tabs.map(\.wide).reduce(0, +), height: height) }
    }

    final class Tab: Press {
        var words = "", on = false, inBar = false, dotted = false, pad: CGFloat = 14, symbolName = ""
        override var ring: CGFloat { bounds.height / 2 }
        var wide: CGFloat { !symbolName.isEmpty ? 38 : measure(words, UI.font(UI.body, .medium)).width + pad * 2 + (dotted ? 14 : 0) }

        override func take(_ new: Press) {
            super.take(new)
            guard let new = new as? Tab else { return }
            (words, on, inBar, dotted, symbolName) = (new.words, new.on, new.inBar, new.dotted, new.symbolName)
        }

        override func draw(_ dirty: NSRect) {
            if on { fill(bounds.insetBy(dx: 1, dy: 1), (bounds.height - 2) / 2, inBar ? UI.ink.withAlphaComponent(0.16) : UI.ink) }
            let ink = on ? (inBar ? UI.ink : UI.panel) : over ? UI.ink : UI.ink2
            if !symbolName.isEmpty { return putSymbol(symbolName, 14, ink, at: NSPoint(x: bounds.midX, y: bounds.midY)) }
            put(words, UI.font(UI.body, .medium), ink, NSRect(x: pad, y: 0, width: bounds.width - pad * 2 + 1, height: bounds.height), middle: true)
            // Something in this group is on.
            if dotted { fill(NSRect(x: bounds.maxX - pad - 6, y: bounds.midY - 3, width: 6, height: 6), 3, UI.pick) }
        }
    }

    // A line of news over the board: what is wrong or happening, and what to do about it.
    final class Notice: Flat {
        private var symbolName: String, color: NSColor
        private(set) var words: String
        private var button: Push?

        init(_ symbolName: String, _ color: NSColor, _ words: String, _ button: Push? = nil) {
            (self.symbolName, self.color, self.words, self.button) = (symbolName, color, words, button)
            super.init(frame: .zero)
            if let button { addSubview(button) }
        }

        required init?(coder: NSCoder) { nil }

        override func take(_ new: Flat) -> Bool {
            guard let new = new as? Notice, (button == nil) == (new.button == nil) else { return false }
            (symbolName, color, words) = (new.symbolName, new.color, new.words)
            if let button, let from = new.button { return patch(button, with: from) }
            return true
        }

        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
        override func accessibilityLabel() -> String? { words }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            guard let button else { return }
            let w = button.intrinsicContentSize.width
            button.set(size.width - w - 8, (size.height - 32) / 2, w, 32)
        }

        override func draw(_ dirty: NSRect) {
            fill(bounds, UI.r2, UI.tile)
            putSymbol(symbolName, 15, color, at: NSPoint(x: 24, y: bounds.midY), .semibold)
            put(
                words, UI.font(UI.body, .medium), UI.ink,
                NSRect(x: 44, y: 0, width: bounds.width - 60 - (button?.intrinsicContentSize.width ?? 0), height: bounds.height), lines: 2, middle: true)
        }
    }
#endif
