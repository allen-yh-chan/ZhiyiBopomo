// Run outside the input method's sandbox to inspect the shared TIS registration.
// The diagnostic never selects a source, enables a mode or removes a cache file.
import Carbon
import Foundation

private let current = "org.zhiyibopomo.inputmethod.zhiyi"
private let previous = "org.contextzhuyin.inputmethod.zhiyi"
private let mode = current + ".zhuyin"

private struct Source {
    let bundle: String
    let inputMode: String?
    let enabled: Bool
}

private enum Registration: String {
    case current = "CURRENT"
    case mismatch = "LEGACY_BUNDLE"
    case unknown = "UNKNOWN"
}

private func registration(_ sources: [Source]) -> Registration {
    // A mode can carry today's identifier while its owning bundle is obsolete.
    // The system-generated InputSourceID is not the input mode identifier.
    let owners = sources.filter { $0.inputMode == mode }
    guard owners.count == 1, let owner = owners.first else { return .unknown }
    if owner.bundle == previous { return .mismatch }
    let parentEnabled = sources.contains { $0.bundle == current && $0.inputMode == nil && $0.enabled }
    return parentEnabled && owner.bundle == current && owner.enabled ? .current : .unknown
}

private func observedRegistration() -> Registration {
    guard let list = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] else { return .unknown }
    return registration(list.compactMap { source in
        func property(_ key: CFString) -> AnyObject? {
            guard let ref = TISGetInputSourceProperty(source, key) else { return nil }
            return Unmanaged<AnyObject>.fromOpaque(ref).takeUnretainedValue()
        }
        guard let bundle = property(kTISPropertyBundleID) as? String,
              bundle == current || bundle == previous else { return nil }
        return Source(bundle: bundle, inputMode: property(kTISPropertyInputModeID) as? String,
                      enabled: (property(kTISPropertyInputSourceIsEnabled) as? Bool) == true)
    })
}

private func repair() throws {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods/知意注音.app")
    guard !IsSecureEventInputEnabled(), url.resolvingSymlinksInPath().path == url.path,
          let bundle = Bundle(url: url), bundle.bundleIdentifier == current,
          let modes = bundle.object(forInfoDictionaryKey: "ComponentInputModeDict") as? [String: Any],
          (modes["tsInputModeListKey"] as? [String: Any])?[mode] != nil else {
        print("請離開密碼欄位，並確認目前帳號已安裝知意注音。")
        exit(2)
    }
    let verify = Process()
    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    verify.arguments = ["--verify", "--deep", "--strict", url.path]
    try verify.run()
    verify.waitUntilExit()
    guard verify.terminationStatus == 0, observedRegistration() == .mismatch else {
        print("簽章檢查未通過或登錄狀態已改變，未重新註冊。")
        exit(2)
    }
    let result = TISRegisterInputSource(url as CFURL)
    guard result == noErr else {
        print("重新註冊失敗，系統回傳 \(result)。")
        exit(1)
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.8))
}

private func selfTest() {
    let parent = Source(bundle: current, inputMode: nil, enabled: true)
    let valid = Source(bundle: current, inputMode: mode, enabled: true)
    let stale = Source(bundle: previous, inputMode: mode, enabled: true)
    precondition(registration([parent, valid]) == .current)
    precondition(registration([stale]) == .mismatch)
    precondition(registration([parent, stale, valid]) == .unknown)
    precondition(registration([valid]) == .unknown)
    precondition(registration([parent, Source(bundle: current, inputMode: mode, enabled: false)]) == .unknown)
    precondition(registration([Source(bundle: previous, inputMode: previous + ".zhuyin", enabled: true)]) == .unknown)
    print("Zhiyi registration checks passed")
}

switch Array(CommandLine.arguments.dropFirst()) {
case ["--self-test"]:
    selfTest()
case [], ["--repair"]:
    guard getuid() != 0 else { print("請用目前登入的帳號執行。"); exit(2) }
    var status = observedRegistration()
    if status == .mismatch && CommandLine.arguments.last == "--repair" {
        try repair()
        status = observedRegistration()
    }
    print(status.rawValue)
    exit(status == .current ? 0 : 1)
default:
    print("usage: swift scripts/zhiyi-registration.swift [--repair | --self-test]")
    exit(2)
}
