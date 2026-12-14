import AppKit
import SwiftUI
import ShanjieKit
import ShanjieInstall

// Local key events only. No input-source registration, event tap, clipboard or other apps.
@MainActor
final class TrialWindow: NSWindow, NSWindowDelegate {
    var trial: Trial?
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, isKeyWindow,
           event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           trial?.handle(event) == true { return }
        super.sendEvent(event)
    }
    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
}

struct TrialView: View {
    let trial: Trial
    @ObservedObject var document: TrialDocument
    @State private var example: Example?
    @State private var installed = false
    @State private var switchStatus: String?
    private let imeID = ZhiyiBopomo.bundleID
    let accent = Color(red: 0.02, green: 0.48, blue: 0.42)

    private func checkInstallation() {
        installed = Registration.isAccepted(bundleID: imeID)
        switchStatus = nil
    }

    // Explicit opt-in only. Never register, enable or change the selected source on launch.
    private func selectInstalledInputMethod() {
        let failed = "未切換。請從選單列選擇知意注音。"
        guard Registration.isAccepted(bundleID: imeID), Registration.selectMode(bundleID: imeID) else {
            switchStatus = failed
            return
        }
        switchStatus = "正在確認輸入方式…"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            switchStatus = Registration.isCurrentMode(bundleID: imeID) ? "已切換，請到其他 App 試打。" : failed
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("知").font(.title.bold()).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(accent, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(ZhiyiBopomo.title).font(.title2.bold())
                    Text(ZhiyiBopomo.tagline).foregroundStyle(.secondary)
                }
                Spacer()
                Button("清空", systemImage: "arrow.counterclockwise") { trial.reset(); example = nil }
                    .keyboardShortcut("k", modifiers: .command)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("直接打字，或點選例句重新試打").font(.headline)
                    Spacer()
                    Text("標準大千鍵盤  ·  聊天模式  ·  免安裝試打").font(.callout).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    ForEach(Example.samples, id: \.title) { sample in
                        Button(sample.title) {
                            trial.reset(before: sample.before)
                            example = sample
                            trial.replay(sample.keys)
                        }
                    }
                }
                if let example {
                    Text("鍵位  " + example.keys.replacingOccurrences(of: " ", with: "␣") + "     ␣ 為空白鍵")
                        .font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                } else {
                    Text("試試「還有哪些待辦」，接著打「公司」，觀察組字如何變化。").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                ScrollViewReader { reader in
                    ScrollView {
                        if document.committed.isEmpty && document.marked.isEmpty {
                            Text("在此視窗開始輸入…").foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            CompositionText(committed: document.committed, marked: document.marked,
                                            cursor: document.cursor, accent: accent)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .font(.system(size: 24)).lineSpacing(6)
                    .onChange(of: document.committed + document.marked) { reader.scrollTo("end") }
                }
                Divider()
                if document.candidates.isEmpty {
                    Text(document.hint.isEmpty ? "用 ← → 移到要改的字前，按空白鍵或 ↓ 選字      Enter 送出      Esc 取消組字" : document.hint)
                        .foregroundStyle(.secondary).frame(height: 32)
                } else {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(document.candidates.indices, id: \.self) { index in
                                Button("\(index + 1)  \(document.candidates[index])") { document.onSelect?(index) }
                                    .buttonStyle(.borderedProminent)
                                    .tint(index == document.selected ? accent : .secondary)
                            }
                        }
                    }.frame(height: 32)
                }
            }
            .padding(20).background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
            HStack {
                Label(switchStatus ?? "試打只在這個視窗內進行，關閉後不保存文字。", systemImage: switchStatus == nil ? "lock" : "keyboard")
                    .foregroundStyle(.secondary).font(.callout)
                Spacer()
                if installed {
                    Button("切換系統輸入法至知意", action: selectInstalledInputMethod)
                }
            }
        }
        .onAppear(perform: checkInstallation)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in checkInstallation() }
        .padding(28).frame(minWidth: 720, idealWidth: 800, minHeight: 430, idealHeight: 490)
    }
}

let app = NSApplication.shared
if CommandLine.arguments.dropFirst().first == "--selftest" {
    guard Bundle.main.bundleIdentifier == "org.zhiyibopomo.trial",
          Bundle.main.infoDictionary?["CFBundleExecutable"] as? String == "ZhiyiBopomoTrial",
          Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") == nil else {
        print("Trial bundle identity check failed")
        exit(1)
    }
    // Only synthetic keys and an in-memory document. Exit before creating any window.
    let trial = Trial(resources: Bundle.main.resourceURL!, secureInput: { false })
    guard trial.verify() else { print("Trial self-test failed"); exit(1) }
    print("Trial self-test passed")
    exit(0)
}
let trial = Trial(resources: Bundle.main.resourceURL!)
app.setActivationPolicy(.regular)
let bar = NSMenu()
let appMenu = NSMenu()
appMenu.addItem(withTitle: "關閉視窗", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
appMenu.addItem(withTitle: "結束知意注音試打", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
let menuItem = NSMenuItem()
bar.addItem(menuItem)
menuItem.submenu = appMenu
app.mainMenu = bar
let window = TrialWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 490),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
window.title = "知意注音試打"
window.isReleasedWhenClosed = false
window.delegate = window
window.trial = trial
window.contentView = NSHostingView(rootView: TrialView(trial: trial, document: trial.document))
window.center()
window.makeKeyAndOrderFront(nil)
app.activate()
app.run()
