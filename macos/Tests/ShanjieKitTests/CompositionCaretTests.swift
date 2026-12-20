import AppKit
import XCTest
@testable import ShanjieKit

@MainActor
final class CompositionCaretTests: XCTestCase {
    private func composing(_ bundle: String? = nil, secure: @escaping () -> Bool = { false }) throws -> Controller {
        let shell = Shell(resources: try XCTUnwrap(TestData.resources()), panel: FakePanel(), isSecureInput: secure,
                          layoutStore: MemoryLayoutStore(), learningDirectory: nil, dialogs: FakeDialogs(),
                          demoteStore: MemoryDemoteStore(), predictionStore: MemoryPredictionStore(),
                          abbreviationStore: MemoryAbbreviationStore(), englishStore: MemoryEnglishStore(overwrite: true),
                          acgPackStore: MemoryAcgPackStore(), quotePackStore: MemoryQuotePackStore(), glassTintStore: MemoryGlassTintStore(),
                          candidateOrientationStore: MemoryCandidateOrientationStore(), rerankStore: MemoryRerankStore(),
                          rerankRunner: HeldRerankRunner(), profileModeStore: MemoryProfileModeStore(),
                          appProfileStore: MemoryAppProfileStore(), forwardSelection: true, spacingStore: MemorySpacingStore())
        let c = Controller(shell, bundle: bundle)
        c.session.activate()
        c.type("2u4u4wu6")
        XCTAssertEqual(c.client.marked.count, 3)
        XCTAssertNil(c.client.caretPosition)
        return c
    }

    func testZhiyiBopomoCaretMeasuresMixedTextByGlyphs() throws {
        let font = try XCTUnwrap(NSFont.userFixedPitchFont(ofSize: 14))
        let pitch = font.maximumAdvancement.width
        let text = "第一題，A1"
        let positions = [0, 14, 28, 42, 56, 56 + pitch, 56 + 2 * pitch] as [CGFloat]
        for (cursor, x) in positions.enumerated() {
            let frame = CompositionCaret.frame(text, cursor: cursor, selectionAtEnd: true) { index in
                NSRect(x: (40 + pitch * CGFloat(index)).rounded(), y: 60, width: 1, height: 18)
            }
            XCTAssertEqual(try XCTUnwrap(frame).midX, 40 + x, accuracy: 0.6)
        }
    }

    func testZhiyiBopomoCaretTracksShapedGridAtTwoFontSizes() throws {
        for size: CGFloat in [14, 16] {
            let font = try XCTUnwrap(NSFont(name: "Menlo", size: size))
            let pitch = font.maximumAdvancement.width
            let height = ceil(font.ascender - font.descender + font.leading)
            let text = "第一題第四題第五題"
            for cursor in 0...text.count {
                let frame = CompositionCaret.frame(text, cursor: cursor, selectionAtEnd: true) { index in
                    NSRect(x: 40 + CGFloat(index) * pitch, y: 60, width: 1, height: height)
                }
                XCTAssertEqual(try XCTUnwrap(frame).midX, 40 + CGFloat(cursor) * size, accuracy: 0.6)
            }
        }
    }

    func testZhiyiBopomoCaretRejectsAmbiguousWidthsAndDrift() {
        for (text, cursor, pitch, height) in [
            ("第一題", 2, 14.0, 24.0), ("第一題", 1, 2.0, 18.0),
            ("第一題第四題第五題", 8, 8.5, 19.0), ("中文AB中文CD中文", 9, 8.5, 19.0)
        ] {
            XCTAssertNil(CompositionCaret.frame(text, cursor: cursor) { index in
                NSRect(x: 40 + CGFloat(index) * pitch, y: 60, width: 1, height: height)
            })
        }
        XCTAssertNil(CompositionCaret.frame("甲", cursor: 0) { _ in XCTFail(); return .zero })
        XCTAssertNil(CompositionCaret.frame("甲乙丙丁", cursor: 2) { index in
            NSRect(x: [40, 50, 56, 64][index], y: 60, width: 1, height: 18)
        })
    }

    func testZhiyiBopomoCaretStopsAfterReentrantDeactivation() throws {
        let c = try composing()
        c.press(123)
        XCTAssertEqual(c.client.caretPosition, 2)
        var called = false
        c.client.onSelectionRead = { [weak c] in
            called = true
            c?.session.deactivate()
        }
        c.press(123)
        XCTAssertTrue(called)
        XCTAssertNil(c.client.caretPosition)
    }

    func testZhiyiBopomoCaretLeavesNormalGlyphsAndWrappedLinesAlone() {
        for cursor in 0...3 {
            XCTAssertNil(CompositionCaret.frame("第一題", cursor: cursor, selectionAtEnd: true) { index in
                NSRect(x: 40 + CGFloat(index) * 14, y: 60, width: 1, height: 24)
            })
            for width: CGFloat in [8, 12, 16] {
                XCTAssertNil(CompositionCaret.frame("第一題", cursor: cursor, selectionAtEnd: true) { index in
                    NSRect(x: 40 + CGFloat(index) * width, y: 60, width: width, height: 18)
                })
            }
            XCTAssertNil(CompositionCaret.frame("第一題", cursor: cursor) { index in
                NSRect(x: 40 + CGFloat(index) * 8, y: index == 2 ? 38 : 60, width: 1, height: 18)
            })
            XCTAssertNil(CompositionCaret.frame("第一題", cursor: cursor) { index in
                NSRect(x: 40 + CGFloat(index) * 12, y: 60, width: 1, height: 17)
            })
        }
    }

    func testZhiyiBopomoCaretSkipsContiguousPairEvenWithinNarrowGrid() {
        let cells = [NSRect(x: 40, y: 60, width: 1, height: 18),
                     NSRect(x: 48, y: 60, width: 8, height: 18),
                     NSRect(x: 56, y: 60, width: 8, height: 18)]
        for cursor in [2, 3] {
            XCTAssertNil(CompositionCaret.frame("第一題", cursor: cursor) { cells[$0] })
        }
    }

    func testZhiyiBopomoCaretRejectsUnusableGeometryAndSplitGraphemes() {
        let same = NSRect(x: 40, y: 60, width: 8, height: 18)
        XCTAssertNil(CompositionCaret.frame("甲乙", cursor: 1) { _ in same })
        XCTAssertNil(CompositionCaret.frame("甲乙", cursor: 1) { _ in .zero })
        for (text, index) in [("甲😀乙", 2), ("a\u{301}乙", 1), ("甲乙", -1), ("甲乙", 3)] {
            XCTAssertNil(CompositionCaret.frame(text, cursor: index) { _ in XCTFail(); return same })
        }
    }

    func testZhiyiBopomoCaretArrowsAndCommit() throws {
        let c = try composing()
        let original = c.client.marked
        for (key, index) in [(123, 2), (123, 1), (123, 0), (124, 1), (124, 2), (124, 3)] {
            c.press(UInt16(key))
            XCTAssertEqual(c.client.caretPosition, index)
            XCTAssertTrue(c.client.caretAtEndHint)
            XCTAssertEqual(c.client.marked, original)
            XCTAssertTrue(c.client.text.isEmpty)
        }
        c.press(Keys.enter)
        XCTAssertNil(c.client.caretPosition)
        XCTAssertEqual(c.client.text, original)
    }

    func testZhiyiBopomoCaretCandidateAndFocus() throws {
        let c = try composing()
        c.client.line = nil
        c.press(123)
        XCTAssertNotNil(c.client.caretPosition)
        c.press(125)
        XCTAssertNil(c.client.caretPosition)
        XCTAssertTrue(c.panel.visible)
        c.press(124)
        XCTAssertNil(c.client.caretPosition)
        c.press(Keys.esc)
        c.press(123)
        XCTAssertNotNil(c.client.caretPosition)
        c.session.deactivate()
        XCTAssertNil(c.client.caretPosition)
    }

    private func cursor(_ c: Controller) throws -> Int {
        var cursor: Int?
        if case .mark(_, let at, _)? = c.client.calls.last { cursor = at }
        return try XCTUnwrap(cursor)
    }

    func testZhiyiBopomoCaretFollowsPickInsideComposition() throws {
        for click in [false, true] {
            let c = try composing()
            for _ in 0..<3 { c.press(123) }
            XCTAssertEqual(c.client.caretPosition, 0)
            c.press(125)
            XCTAssertNil(c.client.caretPosition)
            XCTAssertTrue(c.panel.visible)
            if click { XCTAssertTrue(c.session.candidateSelected(at: 0)) } else { c.press(Keys.enter) }
            let next = try cursor(c)
            XCTAssertTrue(c.client.text.isEmpty)
            XCTAssertGreaterThan(next, 0, "the pick moves on")
            XCTAssertLessThan(next, c.client.marked.utf16.count)
            XCTAssertEqual(c.client.caretPosition, next, "click: \(click)")
        }
    }

    func testZhiyiBopomoCaretFollowsInsertionButNotTypingAtEnd() throws {
        let c = try composing()
        c.press(123)
        c.type("2")
        let inside = try cursor(c)
        XCTAssertLessThan(inside, c.client.marked.utf16.count)
        XCTAssertEqual(c.client.caretPosition, inside)
        let d = try composing()
        let reads = d.client.reads
        d.type("2")
        XCTAssertNil(d.client.caretPosition)
        XCTAssertEqual(d.client.reads, reads, "typing at the end asks the client nothing more")
    }

    func testZhiyiBopomoCaretAfterPickLeavesNativeAndSecureAlone() throws {
        let native = try composing("org.example.editor")
        for _ in 0..<3 { native.press(123) }
        native.press(125)
        native.client.onSelectionRead = { native.client.selectedOverride = NSRange(location: (try? self.cursor(native)) ?? 0, length: 0) }
        native.press(Keys.enter)
        XCTAssertNil(native.client.caretPosition)
        var secure = false
        let c = try composing(secure: { secure })
        for _ in 0..<3 { c.press(123) }
        c.press(125)
        secure = true
        c.session.candidateSelected(at: 0)
        XCTAssertNil(c.client.caretPosition)
    }

    func testZhiyiBopomoCaretFollowsClientCapabilities() throws {
        let c = try composing("org.example.editor")
        let before = c.client.requested
        c.client.markedOverride = NSRange(location: NSNotFound, length: 0)
        c.press(123)
        XCTAssertNil(c.client.caretPosition)
        c.client.markedOverride = nil
        c.client.selectedOverride = NSRange(location: 1, length: 0)
        c.press(123)
        XCTAssertNil(c.client.caretPosition)
        c.client.selectedOverride = NSRange(location: NSNotFound, length: 0)
        c.press(124)
        XCTAssertNotNil(c.client.caretPosition)
        XCTAssertFalse(c.client.caretAtEndHint)
        XCTAssertEqual(c.client.requested, before)
    }

    func testZhiyiBopomoCaretScope() throws {
        let native = try composing("org.example.editor")
        native.client.before = "😀前"
        native.client.selectedOverride = NSRange(location: 5, length: 0)
        native.press(123)
        XCTAssertNil(native.client.caretPosition)
        var secure = false
        let c = try composing(secure: { secure })
        c.press(123)
        XCTAssertNotNil(c.client.caretPosition)
        secure = true
        c.press(124)
        XCTAssertNil(c.client.caretPosition)
    }
}
