#if canImport(AppKit)
    import AppKit

    // One palette, one type scale, one spacing and one radius system for the whole window.
    // Colour carries meaning: ink is what a control is set to, the accent is what is picked, the lamp is a light
    // that is on (on the mixer, and on anything muted), green is connected and amber needs you.
    enum UI {
        private static func c(_ dark: UInt32, _ light: UInt32, _ darkAlpha: CGFloat = 1, _ lightAlpha: CGFloat = 1) -> NSColor {
            func rgb(_ v: UInt32, _ a: CGFloat) -> NSColor {
                NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
            }
            return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark, darkAlpha) : rgb(light, lightAlpha) }
        }

        // What a board is drawn on: the app icon's ivory, and graphite in the dark.
        static let plate = c(0x2B2B2F, 0xEAE5DA)
        // A light that is on, and its colour as words, dark or light enough to read.
        static let lamp = c(0xFF6232, 0xF0501E), muted = c(0xFF7B52, 0xA5310A)

        static let window = c(0x18181A, 0xF9F8F6)
        static let side = c(0x232326, 0xECEAE5)
        static let panel = c(0x202023, 0xFFFFFF)
        static let tile = c(0x2E2E33, 0xEDEAE4)
        static let tileOver = c(0x3A3A40, 0xE3DFD6)
        static let field = c(0x141416, 0xFFFFFF)

        // The hardware: raised caps catch light, slots are cut in.
        static let capTop = c(0x54545B, 0x434347)
        static let capBottom = c(0x3A3A40, 0x1F1F21)
        static let slot = c(0x0F0F11, 0x232325)
        static let groove = c(0x0F0F11, 0xC9C3B4)  // a fader's slot: light in light mode, so the dark part is the level, as on the dials
        static let mark = c(0xF6F2EA, 0xF6F2EA)

        static let ink = c(0xF6F2EA, 0x1E1C19)
        static let ink2 = c(0xB2AFA9, 0x5B564D)
        static let ink3 = c(0x807D78, 0x8B8477)
        static let line = c(0xFFFFFF, 0x000000, 0.09, 0.10)
        static let track = c(0xF6F2EA, 0x1E1C19, 0.13, 0.14)

        static let onLamp = c(0x2A0D03, 0x2A0D03)
        static let good = c(0x43D06E, 0x12702F)
        static let warn = c(0xFFBE45, 0x804C00)
        static var pick: NSColor { .controlAccentColor }
        static let pickWash = NSColor(name: nil) { _ in NSColor.controlAccentColor.withAlphaComponent(0.15) }

        // Type: five sizes of the system face.
        static let small: CGFloat = 11, body: CGFloat = 13, title: CGFloat = 15, large: CGFloat = 20, huge: CGFloat = 32
        static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: size, weight: weight) }
        static func digits(_ size: CGFloat, _ weight: NSFont.Weight = .medium) -> NSFont { .monospacedDigitSystemFont(ofSize: size, weight: weight) }

        // Spacing goes up in fours: 4, 8, 12, 16, 24. Radii: a field or tile, a key or card, the plate.
        static let r1: CGFloat = 8, r2: CGFloat = 12, r3: CGFloat = 20
    }

    // MARK: Drawing

    func rounded(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius) }

    func fill(_ r: NSRect, _ radius: CGFloat, _ color: NSColor) {
        color.setFill()
        rounded(r, radius).fill()
    }

    // A line inside the edge, so it never adds to the size.
    func edge(_ r: NSRect, _ radius: CGFloat, _ color: NSColor, _ width: CGFloat = 1, dash: [CGFloat] = []) {
        let path = rounded(r.insetBy(dx: width / 2, dy: width / 2), max(radius - width / 2, 0))
        path.lineWidth = width
        if !dash.isEmpty { path.setLineDash(dash, count: dash.count, phase: 0) }
        color.setStroke()
        path.stroke()
    }

    func shadowed(_ y: CGFloat, _ blur: CGFloat, _ alpha: CGFloat, _ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -y)
        shadow.shadowBlurRadius = blur
        shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
        shadow.set()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }

    // Languages written without spaces, where a line may end after any word.
    private var spaceless: Bool { [.ja, .zh].contains(Language.current) }

    // Where a line may end: after a space or a slash, as "Воспроизведение/пауза" is one long word, and in Japanese and
    // Chinese, which have no spaces, after a word with its particle.
    private func pieces(_ text: String) -> [String] {
        var out: [String] = []
        if spaceless {
            let text = text as NSString
            var from = 0
            text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byWords) { word, range, _, _ in
                // Hiragana alone is a particle, or the end of the word before it.
                let tail = word!.unicodeScalars.allSatisfy { (0x3040...0x309F).contains($0.value) }
                if range.location > from, !tail { out.append(text.substring(with: NSRange(location: from, length: range.location - from))); from = range.location }
            }
            out.append(text.substring(from: from))
            return out
        }
        for c in text {
            if let last = out.last?.last, last != " ", last != "/" { out[out.count - 1].append(c) } else { out.append(String(c)) }
        }
        return out
    }

    private func styled(_ text: String, _ font: NSFont, _ color: NSColor, _ align: NSTextAlignment, _ lines: Int, _ width: CGFloat) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        style.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        let parts = lines == 1 ? [] : pieces(text)
        // A word wider than its box breaks at a syllable, never just anywhere.
        if parts.contains(where: { ($0.trimmingCharacters(in: .whitespaces) as NSString).size(withAttributes: [.font: font]).width > width }) { style.hyphenationFactor = 1 }
        // They would otherwise break between any two characters.
        let glue = spaceless ? "\u{2060}" : ""
        let text = lines == 1 ? text : parts.map { $0.map(String.init).joined(separator: glue) }.joined(separator: "\u{200B}")
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .init("NSLanguage"): Language.current.rawValue])
    }

    func measure(_ text: String, _ font: NSFont, width: CGFloat = 10_000, lines: Int = 1) -> NSSize {
        let line = ceil(font.ascender - font.descender + font.leading)
        let size = styled(text, font, .black, .left, lines, width).boundingRect(
            with: NSSize(width: width, height: (line + 1) * CGFloat(lines) + 1), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        ).size
        return NSSize(width: ceil(size.width), height: ceil(size.height))
    }

    // Text in a box, from the top or on its middle, cut with an ellipsis after its last line. Returns its height.
    @discardableResult
    func put(
        _ text: String, _ font: NSFont, _ color: NSColor, _ box: NSRect, _ align: NSTextAlignment = .left, lines: Int = 1,
        middle: Bool = false
    ) -> CGFloat {
        let height = measure(text, font, width: box.width, lines: lines).height
        var place = box
        if middle { place.origin.y += ((box.height - height) / 2).rounded(.down) }
        place.size.height = height + 2
        styled(text, font, color, align, lines, box.width).draw(with: place, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        return height
    }

    // Whether every word of a text fits a width, so nothing has to break inside one.
    func wordsFit(_ text: String, _ font: NSFont, _ width: CGFloat) -> Bool {
        pieces(text).allSatisfy { measure($0.trimmingCharacters(in: .whitespaces), font).width <= width }
    }

    // `inner` is for the mark inside a filled shape, which would vanish in the shape's own colour.
    func symbol(_ name: String, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .medium, inner: NSColor? = nil) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(.init(paletteColors: inner.map { [$0, color] } ?? [color])))
    }

    func putSymbol(_ name: String, _ size: CGFloat, _ color: NSColor, at c: NSPoint, _ weight: NSFont.Weight = .medium, inner: NSColor? = nil) {
        // The palette takes a fixed colour, so resolve it in the appearance being drawn.
        let fixed = color.usingColorSpace(.sRGB) ?? color
        guard let image = symbol(name, size, fixed, weight, inner: inner.map { $0.usingColorSpace(.sRGB) ?? $0 }) else { return }
        image.draw(
            in: NSRect(x: c.x - image.size.width / 2, y: c.y - image.size.height / 2, width: image.size.width, height: image.size.height),
            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    func putImage(_ image: NSImage?, _ side: CGFloat, at c: NSPoint, alpha: CGFloat = 1) {
        image?.draw(
            in: NSRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side), from: .zero, operation: .sourceOver, fraction: alpha,
            respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
#endif
