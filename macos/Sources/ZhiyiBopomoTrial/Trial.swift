import AppKit
import Carbon
import ShanjieKit

/// The only document available to this client belongs to this window.
@MainActor
final class TrialDocument: ObservableObject, TextClient, CandidatePanel, LearningDialogs {
    let bundleIdentifier = Bundle.main.bundleIdentifier
    var appearance: NSAppearance? { nil }
    @Published var committed = ""
    @Published private(set) var marked = ""
    @Published private(set) var cursor = 0
    @Published private(set) var candidates: [String] = []
    @Published private(set) var selected = -1
    @Published private(set) var hint = ""
    var onSelect: ((Int) -> Void)?

    func insertText(_ text: String, replacementRange: NSRange) {
        committed += text
        marked = ""
        cursor = 0
    }

    func reset(before: String) {
        committed = before
        marked = ""
        cursor = 0
        hide()
    }

    func setMarkedText(_ text: NSAttributedString, selectionRange: NSRange) {
        marked = text.string
        cursor = min(selectionRange.location, text.length)
    }

    // CompositionText already paints its own caret, including at the end of the line.
    func showCompositionCaret(_ text: String?, cursor: Int, selectionAtEnd: Bool) {}

    func selectedRange() -> NSRange {
        NSRange(location: committed.utf16.count + cursor, length: 0)
    }

    func markedRange() -> NSRange {
        NSRange(location: marked.isEmpty ? NSNotFound : committed.utf16.count, length: marked.utf16.count)
    }

    func attributedSubstring(from range: NSRange) -> NSAttributedString? {
        guard let bounds = Range(range, in: committed) else { return nil }
        return NSAttributedString(string: String(committed[bounds]))
    }

    func lineRect(cursor: Int) -> NSRect? { nil }
    func show(_ words: [String], notes: [String?], selected: Int, columns: Int, first: Int, total: Int, vertical: Int,
              lineRect: NSRect?, appearance: NSAppearance?, glassTint: Double) {
        candidates = words
        self.selected = selected
        hint = ""
    }
    func showHint(_ text: String, vertical: Int, lineRect: NSRect?, appearance: NSAppearance?, glassTint: Double) {
        hide()
        hint = text
    }
    func hide() { candidates = []; selected = -1; hint = "" }
    func setGlassTint(_ glassTint: Double) {}
    func confirmClear(_ answer: @escaping @MainActor (Bool) -> Void) { answer(false) }
    func clearFailed() {}
}

@MainActor
final class Trial {
    let document = TrialDocument()
    private let session: Session

    init(resources: URL, secureInput: @escaping () -> Bool = { IsSecureEventInputEnabled() }) {
        let shell = Shell(resources: resources, panel: document, isSecureInput: secureInput,
            layoutStore: MemoryLayoutStore(), learningDirectory: nil, dialogs: document,
            demoteStore: MemoryDemoteStore(), predictionStore: MemoryPredictionStore(false),
            abbreviationStore: MemoryAbbreviationStore(), englishStore: MemoryEnglishStore(),
            acgPackStore: MemoryAcgPackStore(), quotePackStore: MemoryQuotePackStore(),
            glassTintStore: MemoryGlassTintStore(), candidateOrientationStore: MemoryCandidateOrientationStore(false),
            rerankStore: MemoryRerankStore(true), rerankRunner: QueueRerankRunner(),
            profileModeStore: MemoryProfileModeStore(ProfileMode.chat.rawValue), appProfileStore: MemoryAppProfileStore(),
            forwardSelection: true, contextModel: true, spacingStore: MemorySpacingStore())
        session = Session(shell: shell, client: document)
        session.activate()
    }

    func reset(before: String = "") {
        session.deactivate()
        document.reset(before: before)
        session.activate()
    }

    func handle(_ event: NSEvent) -> Bool {
        if session.handle(event) { return true }
        guard document.marked.isEmpty else { return false }
        switch event.keyCode {
        case 51:
            if !document.committed.isEmpty { document.committed.removeLast() }
        case 36, 76: document.committed += "\n"
        case 49: document.committed += " "
        default: return false
        }
        return true
    }
}
