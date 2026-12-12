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

private func installedApp(in directory: URL) -> URL? {
    let fm = FileManager.default
    // Listing also detects dangling links, which fileExists would skip.
    guard directory.resolvingSymlinksInPath().path == directory.path,
          let names = try? fm.contentsOfDirectory(atPath: directory.path) else { return nil }
    let matches = names.filter { $0 == "知意注音.app" || $0 == "Zhiyi Bopomo.app" }
    guard matches.count == 1, let name = matches.first else { return nil }
    let app = directory.appendingPathComponent(name)
    guard let info = try? fm.attributesOfItem(atPath: app.path),
          info[.type] as? FileAttributeType == .typeDirectory else { return nil }
    return app
}

private func repair() throws {
    let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods")
    guard !IsSecureEventInputEnabled() else {
        print("安全輸入仍在使用中。請離開密碼欄，完成或取消登入後再試。")
        exit(2)
    }
    guard let url = installedApp(in: directory) else {
        print("請確認目前帳號只安裝一份知意注音（知意注音.app 或 Zhiyi Bopomo.app），且不是連結。詳見 ZhiyiBopomo.md「更新與輸入來源」。")
        exit(2)
    }
    guard let bundle = Bundle(url: url), bundle.bundleIdentifier == current else {
        print("安裝包的識別碼不符或無法讀取。請核對版本及來源，保留原檔。")
        exit(2)
    }
    guard let modes = bundle.object(forInfoDictionaryKey: "ComponentInputModeDict") as? [String: Any],
          (modes["tsInputModeListKey"] as? [String: Any])?[mode] != nil else {
        print("安裝包缺少知意注音模式。請檢查安裝包是否完整，再嘗試登錄。")
        exit(2)
    }
    let verify = Process()
    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    verify.arguments = ["--verify", "--deep", "--strict", url.path]
    try verify.run()
    verify.waitUntilExit()
    guard verify.terminationStatus == 0, !IsSecureEventInputEnabled(),
          installedApp(in: directory)?.path == url.path, observedRegistration() == .mismatch else {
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

private func testInstalledPath() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: dir) }
    let chinese = dir.appendingPathComponent("知意注音.app")
    let english = dir.appendingPathComponent("Zhiyi Bopomo.app")
    precondition(installedApp(in: dir) == nil)
    try fm.createDirectory(at: chinese, withIntermediateDirectories: false)
    precondition(installedApp(in: dir)?.path == chinese.path)
    try fm.createDirectory(at: english, withIntermediateDirectories: false)
    precondition(installedApp(in: dir) == nil)
    try fm.removeItem(at: chinese)
    precondition(installedApp(in: dir)?.path == english.path)
    let alias = dir.appendingPathComponent("alias")
    try fm.createSymbolicLink(at: alias, withDestinationURL: dir)
    precondition(installedApp(in: alias) == nil)
    try fm.createSymbolicLink(at: chinese, withDestinationURL: dir.appendingPathComponent("missing"))
    precondition(installedApp(in: dir) == nil)
    try fm.removeItem(at: chinese)
    try fm.removeItem(at: english)
    try Data().write(to: english)
    precondition(installedApp(in: dir) == nil)
    try fm.removeItem(at: english)
    try fm.createSymbolicLink(at: english, withDestinationURL: dir)
    precondition(installedApp(in: dir) == nil)
}

private func selfTest() throws {
    try testInstalledPath()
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
    try selfTest()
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
