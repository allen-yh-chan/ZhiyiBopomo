import AppKit

/// IMK positions are relative UTF-16 offsets. Hosts may return terminal cells instead of glyph bounds.
package enum CompositionCaret {
    @MainActor
    package static func frame(_ text: String, cursor: Int, selectionAtEnd: Bool = false, rectAt: (Int) -> NSRect) -> NSRect? {
        guard !text.isEmpty, cursor >= 0,
              let offset = text.utf16.index(text.utf16.startIndex, offsetBy: cursor, limitedBy: text.utf16.endIndex),
              let boundary = String.Index(offset, within: text) else { return nil }

        let last = text.index(before: text.endIndex).utf16Offset(in: text)
        guard last > 0 else { return nil }
        // Only consider the former fallback case. Adjacent glyph boxes already give
        // the host a real insertion boundary, even if selectedRange is stale.
        let start = min(max(0, cursor - 1), last - 1)
        let a = rectAt(start), b = rectAt(start + 1)
        guard valid(a), valid(b), a.minY == b.minY, a.height == b.height,
              b.minX > a.minX else { return nil }
        if a.width >= 2, b.width >= 2, abs(a.maxX - b.minX) < 0.5 { return nil }

        // Require a single narrow grid, with the same pitch near the cursor and
        // across the composition. A missing rectangle or a wrapped row is ambiguous.
        let firstRect = start == 0 ? a : rectAt(0)
        let lastRect = start + 1 == last ? b : rectAt(last)
        guard valid(firstRect), valid(lastRect), firstRect.minY == a.minY, lastRect.minY == a.minY,
              firstRect.height == a.height, lastRect.height == a.height else { return nil }
        let pitch = (lastRect.minX - firstRect.minX) / CGFloat(last)
        // A typical fixed-pitch cell can be slightly wider than half the line
        // height. Keep the stricter bound when the selection is missing.
        let maxPitch = a.height * (selectionAtEnd ? 0.55 : 0.5)
        guard pitch >= 3, pitch <= maxPitch,
              abs(a.minX - firstRect.minX - pitch * CGFloat(start)) <= 1,
              abs(b.minX - firstRect.minX - pitch * CGFloat(start + 1)) <= 1,
              let advance = shapedAdvance(text, cursor: cursor, pitch: pitch) else { return nil }
        // A zero-based selection stuck at the end plus a uniform narrow grid
        // suggests a separately shaped preedit. Otherwise avoid cumulative drift.
        if !selectionAtEnd {
            let cells = text[..<boundary].reduce(0) { $0 + ($1.isASCII ? 1 : 2) }
            guard abs(advance - CGFloat(cells) * pitch) < pitch else { return nil }
        }
        return bar(firstRect.minX + advance, a)
    }

    private static func valid(_ rect: NSRect) -> Bool {
        rect.origin != .zero && rect.origin.x.isFinite && rect.origin.y.isFinite &&
            rect.height.isFinite && rect.height > 0 && rect.width.isFinite && rect.width >= 0
    }

    private static func bar(_ x: CGFloat, _ line: NSRect) -> NSRect {
        NSRect(x: x - 1, y: line.minY, width: 2, height: line.height)
    }

    private static func shapedAdvance(_ text: String, cursor: Int, pitch: CGFloat) -> CGFloat? {
        guard let base = NSFont.userFixedPitchFont(ofSize: 1), base.maximumAdvancement.width > 0 else { return nil }
        let size = (pitch / base.maximumAdvancement.width).rounded()
        guard let font = NSFont.userFixedPitchFont(ofSize: size) else { return nil }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return CTLineGetOffsetForStringIndex(line, cursor, nil)
    }
}
