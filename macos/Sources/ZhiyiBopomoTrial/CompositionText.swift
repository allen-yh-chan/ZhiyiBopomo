import SwiftUI

struct CompositionText: View {
    let committed: String
    let marked: String
    let cursor: Int
    let accent: Color

    var body: some View {
        let text = marked as NSString
        let at = min(cursor, text.length)
        let left = Text(verbatim: text.substring(to: at)).underline().foregroundColor(accent)
        let right = Text(verbatim: text.substring(from: at)).underline().foregroundColor(accent)
            .customAttribute(AfterCaret())
        Text("\(Text(verbatim: committed))\(left)\(right)")
            .textRenderer(CaretRenderer(color: accent))
    }
}

private struct AfterCaret: TextAttribute {}

/// The caret is painted after layout, so it takes no space and cannot cause a line break.
private struct CaretRenderer: TextRenderer {
    let color: Color

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var next: CGRect?
        for line in layout {
            for run in line {
                context.draw(run)
                if next == nil, run[AfterCaret.self] != nil {
                    next = run.typographicBounds.rect
                }
            }
        }
        guard let rect = next ?? layout.last?.typographicBounds.rect else { return }
        let x = next == nil ? rect.maxX : rect.minX
        let bar = CGRect(x: max(0, x - 0.75), y: rect.minY, width: 1.5, height: rect.height)
        context.fill(Path(bar), with: .color(color))
    }
}
