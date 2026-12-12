import Foundation

/// Shared branding for the input method and the standalone typing window.
public enum ZhiyiBopomo {
    public static let bundleID = "org.zhiyibopomo.inputmethod.zhiyi"
    public static let isInputMethod = Bundle.main.bundleIdentifier == bundleID
    public static let name = "知意注音"
    public static let englishName = "Zhiyi Bopomo"
    public static let title = "\(name) · \(englishName)"
    public static let tagline = "知意，懂你想打的字。"
    public static let englishTagline = "Zhiyi — Understands what you mean."
}
