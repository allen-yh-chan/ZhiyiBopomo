import AppKit
import ShanjieKit
import SwiftUI

/// These buttons replay physical keys through the real session. The labels never enter the decoder.
struct Example {
    let title: String
    let keys: String
    let before: String
    init(_ title: String, _ keys: String, before: String = "") {
        self.title = title
        self.keys = keys
        self.before = before
    }
    static let samples = [
        Example("還有哪些待辦", "c96u.3s83vu, 294104"),
        Example("新增一筆待辦", "vup y/ u41u3294104"),
        Example("待辦列出來", "294104xu,4tj x96", before: "幫我把剩下的"),
        Example("第一題", "2u4u4wu6"),
        Example("代辦護照", "294104cj45l4")
    ]
}

@MainActor
extension Trial {
    @discardableResult
    func replay(_ keys: String) -> Bool {
        for key in keys {
            let code = key == " " ? UInt16(49) : KeyMap.ansi.first { $0.value == key }?.key
            guard let code, send(code) else { return false }
        }
        return true
    }

    @discardableResult
    func send(_ code: UInt16, flags: NSEvent.ModifierFlags = []) -> Bool {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
        else { return false }
        return handle(event)
    }

    private func verifyCaretWidth() -> Bool {
        let text = "目前工作有待辦？"
        let font = Font.system(size: 24)
        guard let normal = ImageRenderer(content: Text(verbatim: text).font(font)).cgImage else { return false }
        for offset in 0...text.utf16.count {
            let view = CompositionText(committed: "", marked: text, cursor: offset, accent: .teal)
            guard let image = ImageRenderer(content: view.font(font)).cgImage,
                  image.width == normal.width, image.height == normal.height else {
                print("Caret changed text size at offset \(offset)")
                return false
            }
        }
        return true
    }

    func verify() -> Bool {
        guard verifyCaretWidth() else { return false }
        for example in Example.samples + [Example("團隊的待辦都完成了嗎", "wj062jo42k72941042. j06t/6xk7a87")] {
            reset(before: example.before)
            guard replay(example.keys), document.committed == example.before, !document.marked.isEmpty,
                  send(36), document.committed == example.before + example.title else {
                print("Failed fixture \(example.title)")
                return false
            }
        }
        reset()
        // Commit the first clause exactly as a user can, then start a new composition.
        guard replay("vup y/ u41u3294104"), send(43, flags: .shift), send(36),
              document.committed == "新增一筆待辦，", replay("294104cj45l4"), send(36),
              document.committed == "新增一筆待辦，代辦護照"
        else { print("Failed cross-clause homophone fixture"); return false }
        reset()
        guard replay("vu. 2l4"), send(35, flags: .shift), send(0, flags: .shift),
              send(1, flags: .shift), send(1, flags: .shift), replay("jo653"),
              send(36), document.committed == "修到PASS為止"
        else { print("Failed mixed-script conversion"); return false }
        for lastTone in ["3", "4"] {
            reset()
            guard replay("t/6g4u3ru/ 1j4gj" + lastTone), send(36),
                  document.committed == "程式已經部署"
            else { print("Failed software vocabulary fixture"); return false }
        }
        reset()
        guard replay(Example.samples[0].keys), replay("ej/ n "), send(36),
              document.committed == "還有哪些代辦公司", send(51), document.committed == "還有哪些代辦公"
        else { return false }
        reset()
        // 開頭與中間。從「還有哪些▏待辦」選詞，選完游標要在「辦」後。
        guard replay(Example.samples[0].keys), send(123), send(123), document.cursor == 4,
              send(49), let index = document.candidates.firstIndex(of: "代辦") else { return false }
        document.onSelect?(index)
        guard document.marked == "還有哪些代辦", document.cursor == 6, send(123), send(123),
              send(125), let task = document.candidates.firstIndex(of: "待辦"),
              replay(String(task + 1)), document.cursor == 6,
              send(36), document.committed == "還有哪些待辦" else { return false }
        reset()
        guard replay("294104"), send(115), document.cursor == 0, send(49),
              let first = document.candidates.firstIndex(of: "待辦") else { return false }
        document.onSelect?(first)
        guard document.cursor == 2, send(36), document.committed == "待辦" else { return false }
        reset()
        guard replay("2u4u4wu6"), send(125), document.candidates.contains("題"),
              send(53), document.cursor == 3, send(123), send(49),
              let ti = document.candidates.firstIndex(of: "提") else { return false }
        document.onSelect?(ti)
        guard document.cursor == 3, send(36), document.committed == "第一提" else { return false }
        reset()
        return document.marked.isEmpty && document.committed.isEmpty && document.candidates.isEmpty
    }
}
