import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable {
    case system, simplifiedChinese = "zh-Hans", english = "en"
    var title: String {
        switch self {
        case .system: return L("跟随系统")
        case .simplifiedChinese: return "简体中文"
        case .english: return "English"
        }
    }
    func resolved(preferred: [String]) -> AppLanguage {
        guard self == .system else { return self }
        for code in preferred {
            if code.lowercased().hasPrefix("zh") { return .simplifiedChinese }
            if code.lowercased().hasPrefix("en") { return .english }
        }
        return .english
    }
    static var saved: AppLanguage { AppLanguage(rawValue: UserDefaults.standard.string(forKey: "ui.language.v1") ?? "system") ?? .system }
    static var current: AppLanguage { saved.resolved(preferred: Locale.preferredLanguages) }
}

final class AppLocalization: ObservableObject {
    static let shared = AppLocalization()
    static let didChange = Notification.Name("PipitLanguageDidChange")
    @Published private(set) var selection = AppLanguage.saved
    private var systemObserver: NSObjectProtocol?
    var locale: Locale { Locale(identifier: AppLanguage.current == .english ? "en_US" : "zh_CN") }
    private init() {
        systemObserver = NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.selection == .system else { return }
            self.objectWillChange.send()
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        }
    }
    func select(_ language: AppLanguage) {
        guard selection != language else { return }
        UserDefaults.standard.set(language.rawValue, forKey: "ui.language.v1")
        selection = language
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
    deinit { if let systemObserver { NotificationCenter.default.removeObserver(systemObserver) } }
}

// Central catalog uses Chinese source keys. Arguments are substituted literally, never
// interpreted as printf directives. Reverse lookup lets existing app notices switch too.
enum TranslationCatalog {
    static let english: [String: String] = [
        "额度每 30 秒自动同步，切换账户时自动更新；点击立即刷新。": "Quota syncs every 30 seconds and follows account changes. Click to refresh now.",
        "设置：语言与提醒": "Settings: language and alerts",
        "点击图标设置语言与提醒": "Click the icon for language and alerts",
        "正在核对并重置额度…": "Verifying and resetting quota…",
        "；": "; ",
        "%@ 分钟额度": "%@-minute limit",
        "%@ 天额度": "%@-day limit",
        "%@ 小时额度": "%@-hour limit",
        "%@ 次可用": "%@ available",
        "%@%@（提醒阈值 %@%）": "%@: %@ (threshold %@%)",
        "%@分 %@秒后重置": "Resets in %@m %@s",
        "%@天 %@小时后重置": "Resets in %@d %@h",
        "%@小时 %@分钟后重置": "Resets in %@h %@m",
        "%@，%@ %@%，%@": "%@: %@ %@%; %@",
        "Codex 剩余额度：短窗口 · 长窗口。点击菜单查看或刷新。": "Codex quota: short window · long window. Open the menu to view or refresh.",
        "Codex 接口返回错误。": "The Codex service returned an error.",
        "Codex 未返回有效登录会话，请在 Codex 中确认登录状态。": "No valid Codex session was returned. Check your sign-in in Codex.",
        "Codex 登录状态已更新，正在重新读取。": "Codex sign-in changed. Checking again.",
        "Codex 账户正在切换，正在重新读取。": "Codex account is switching. Checking again.",
        "Codex 返回了无法识别的响应。": "Codex returned an unrecognized response.",
        "Codex 连接中断或查询超时。请检查登录状态和网络后刷新。": "Codex disconnected or the request timed out. Check sign-in and network, then refresh.",
        "Codex 连接未建立。": "Codex is not connected.",
        "Pipit · 测试提醒": "Pipit · Test notification",
        "Pipit · 额度不足": "Pipit · Low quota",
        "Pipit图标，右键设置低额度提醒": "Pipit icon. Right-click for alerts and language.",
        "Pipit展示条": "Pipit edge handle",
        "Pipit展示条，可拖动到顶部、左侧或右侧": "Pipit edge handle. Drag to the top, left or right edge.",
        "。点击查看剩余额度和恢复时间。": ". Click to view your quota and reset time.",
        "上次剩余": "last remaining",
        "上次可用余额": "Last remaining quota",
        "不限量": "Unlimited",
        "低额度提醒": "Low-quota alerts",
        "低额度提醒已开启：剩余 20% 和 10% 时通知，每档每周期一次。": "Low-quota alerts enabled at 20% and 10%, once per threshold per cycle.",
        "使用 1 次官方重置机会？": "Use 1 reset credit?",
        "使用权限状态未知": "Usage status unknown",
        "停靠到右侧": "Dock right",
        "停靠到左侧": "Dock left",
        "停靠到顶部": "Dock at top",
        "停靠到鼠标所在屏幕": "Move to pointer's display",
        "关闭低额度提醒": "Disable low-quota alerts",
        "刷新": "Refresh",
        "刷新额度": "Refresh quota",
        "剩余": "remaining",
        "剩余 %@%": "%@% remaining",
        "发送测试提醒": "Send test notification",
        "取消": "Cancel",
        "取消固定，恢复自动隐藏": "Unpin and resume auto-hide",
        "取消窗口置顶": "Keep window at normal level",
        "可用余额": "Remaining quota",
        "可用重置 %@ 次": "%@ reset credits available",
        "右键设置低额度提醒": "Right-click for alerts and language",
        "同步于 ": "Updated ",
        "固定展开并置顶": "Pin open and keep on top",
        "固定展开并置顶，暂停自动隐藏": "Pin open and on top; pause auto-hide",
        "官方状态：可使用": "Status: Available",
        "官方状态：额度受限": "Status: Quota limited",
        "官方额度重置": "Official quota reset",
        "已固定": "Pinned",
        "已用尽": "exhausted",
        "已达到支出控制上限": "Spending limit reached",
        "开启低额度提醒（20% / 10%）": "Enable low-quota alerts (20% / 10%)",
        "开启提醒（20% / 10%）": "Enable alerts (20% / 10%)",
        "当前 Codex 账户": "Current Codex account",
        "当前无需重置。": "No reset is needed right now.",
        "当前没有可验证的 Codex ChatGPT 登录账户。": "No verified ChatGPT-backed Codex account is signed in.",
        "当前账户": "Current account",
        "当前账户没有可用重置次数。": "This account has no reset credits available.",
        "恢复每周及 5 小时额度，使用时消耗 1 次机会。": "Restores weekly and 5-hour limits; uses 1 reset credit.",
        "拖动调整停靠位置，悬停展开": "Drag to reposition; hover to expand",
        "显示额度小窗": "Show quota window",
        "未固定": "Not pinned",
        "未找到 Codex CLI。请安装 Codex，或设置 CODEX_WIDGET_CLI 后启动。": "Codex CLI not found. Install Codex or set CODEX_WIDGET_CLI before launching.",
        "未提供余额": "Balance unavailable",
        "未检测到 Codex 登录": "No Codex sign-in detected",
        "未检测到登录": "No sign-in detected",
        "查询期间账户发生变化，请重试。": "The account changed during the request. Try again.",
        "核对当前账户与额度…": "Checking account and quota…",
        "正在核对 Codex 账户": "Checking Codex account",
        "正在核对当前账户": "Checking current account",
        "正在核对当前账户，请稍后重新确认。": "Checking the current account. Please confirm again shortly.",
        "正在等待 macOS 通知授权；若未看到提示，可在系统设置 → 通知 → Pipit中允许通知。": "Waiting for macOS notification permission. If no prompt appears, allow Pipit in System Settings → Notifications.",
        "正在连接": "Connecting…",
        "此账户未提供额度窗口": "No quota windows available for this account",
        "每周额度": "Weekly limit",
        "没有可用重置券。": "No reset credits available.",
        "测试提醒发送失败：": "Test notification failed: ",
        "测试提醒已交给 macOS。若未见横幅，请检查系统通知设置及专注模式。": "Test notification sent to macOS. If no banner appears, check notification settings and Focus mode.",
        "用量窗口": "Quota window",
        "登录状态已改变，本次重置已取消。": "Sign-in changed. This reset was canceled.",
        "登录状态已改变，请重新确认。": "Sign-in changed. Please confirm again.",
        "确认重置": "Confirm reset",
        "立即收起": "Collapse now",
        "等待服务端更新": "Waiting for server update",
        "系统暂未允许通知。请到系统设置 → 通知 → Pipit中允许通知，再开启提醒。": "Notifications are not allowed yet. Allow Pipit in System Settings → Notifications, then enable alerts.",
        "系统通知设置…": "Notification settings…",
        "置顶窗口": "Keep window on top",
        "请先开启低额度提醒并允许 macOS 通知。": "Enable low-quota alerts and allow macOS notifications first.",
        "读取官方账户额度…": "Reading account quota…",
        "账户信息暂不可用": "Account info temporarily unavailable",
        "账户信息暂时读取失败，正在重试；这不表示额度耗尽或已经退出登录。": "Account info is temporarily unavailable. Retrying; this does not mean quota is exhausted or you signed out.",
        "账户已切换，本次重置已取消。": "The account changed. This reset was canceled.",
        "账户已登录 · 额度待刷新": "Signed in · quota pending",
        "账户或登录状态已变化，请刷新并重新确认重置。": "The account or sign-in changed. Refresh and confirm the reset again.",
        "账户核对暂不可用": "Account verification unavailable",
        "账户身份待确认": "Account identity pending",
        "账户：%@。将恢复每周及 5 小时额度，并可能消耗 1 次重置机会。当前剩余 %@ 次。": "Account: %@. Restores weekly and 5-hour limits and may use 1 reset credit. Credits available: %@.",
        "边缘自动隐藏": "Auto-hide at edge",
        "这次重置已处理，请查看最新额度。": "This reset was already processed. Check the latest quota.",
        "退出 Pipit": "Quit Pipit",
        "通知已就绪。余量低至 20% 和 10% 时会提醒你；这条测试不会修改额度或消耗重置机会。": "Notifications are ready. You will be alerted at 20% and 10% remaining. This test does not change quota or use a reset credit.",
        "通知权限：尚未授权，点击设置…": "Notifications: not authorized; open settings…",
        "通知权限：已允许": "Notifications: allowed",
        "通知权限：待检查": "Notifications: checking…",
        "通知权限：被系统关闭，点击设置…": "Notifications: disabled by macOS; open settings…",
        "重置时间未提供": "Reset time unavailable",
        "重置未确认：%@": "Reset not confirmed: %@",
        "重置结果未知，请先在 Codex 中核对；重试会沿用同一请求编号。": "Reset outcome unknown. Check Codex first; retrying reuses the same request ID.",
        "重置额度": "Reset quota",
        "额外点数": "Extra credits",
        "额度 30 秒同步 · 切号自动更新": "30s sync · follows account",
        "额度已读取，但账户身份暂未确认；正在核对重置所需的用户与工作区。": "Quota was read, but identity is not yet verified. Checking the user and workspace required for reset.",
        "额度已重置。": "Quota reset completed.",
        "额度提醒发送失败：": "Quota notification failed: ",
        "额度类型": "Quota type",
        "额度读取暂不可用：": "Quota temporarily unavailable: ",
        "语言": "Language",
        "跟随系统": "Follow system",
    ]
    static let reverse = Dictionary(english.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })
    struct Template {
        let zh: String
        let en: String
        let zhRegex: NSRegularExpression
        let enRegex: NSRegularExpression
    }
    static let templates: [Template] = english.compactMap { zh, en in
        guard zh.contains("%@") else { return nil }
        func regex(_ value: String) -> NSRegularExpression {
            try! NSRegularExpression(pattern: "^" + value.components(separatedBy: "%@").map(NSRegularExpression.escapedPattern(for:)).joined(separator: "(.*?)") + "$", options: [.dotMatchesLineSeparators])
        }
        return Template(zh: zh, en: en, zhRegex: regex(zh), enRegex: regex(en))
    }
    static func fill(_ template: String, _ arguments: [String]) -> String {
        let pieces = template.components(separatedBy: "%@")
        guard pieces.count == arguments.count + 1 else { return template }
        return zip(arguments, pieces.dropFirst()).reduce(pieces[0]) { $0 + $1.0 + $1.1 }
    }
    static func text(_ key: String, args: [String] = [], language: AppLanguage) -> String {
        let chinese = language == .simplifiedChinese
        if let en = english[key] { return fill(chinese ? key : en, args) }
        if let zh = reverse[key] { return fill(chinese ? zh : key, args) }
        // Re-render already formatted notices after switching language.
        for template in templates {
            for regex in [template.zhRegex, template.enRegex] {
                let range = NSRange(key.startIndex..<key.endIndex, in: key)
                if let match = regex.firstMatch(in: key, range: range) {
                    let values = (1..<match.numberOfRanges).map { String(key[Range(match.range(at: $0), in: key)!]) }
                    return fill(chinese ? template.zh : template.en, values.map { text($0, language: language) })
                }
            }
        }
        for (zh, en) in english where zh.hasSuffix("：") {
            for prefix in [zh, en] where key.hasPrefix(prefix) {
                return (chinese ? zh : en) + text(String(key.dropFirst(prefix.count)), language: language)
            }
        }
        return key // Backend text and user-provided identifiers are left as received.
    }
}
func L(_ key: String, _ args: String...) -> String {
    TranslationCatalog.text(key, args: args, language: AppLanguage.current)
}
func localizedDate(_ date: Date, dateStyle: DateFormatter.Style, timeStyle: DateFormatter.Style) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: AppLanguage.current == .english ? "en_US" : "zh_CN")
    formatter.dateStyle = dateStyle; formatter.timeStyle = timeStyle
    return formatter.string(from: date)
}

func testLocalization() {
    precondition(AppLanguage.system.resolved(preferred: ["zh-Hant-TW"]) == .simplifiedChinese)
    precondition(AppLanguage.system.resolved(preferred: ["en-GB"]) == .english)
    precondition(AppLanguage.system.resolved(preferred: ["fr-FR"]) == .english)
    precondition(AppLanguage.english.resolved(preferred: ["zh-Hans"]) == .english)
    for (zh, en) in TranslationCatalog.english {
        precondition(!en.isEmpty)
        precondition(zh.components(separatedBy: "%@").count == en.components(separatedBy: "%@").count)
        precondition(TranslationCatalog.text(zh, language: .english) == en)
        precondition(TranslationCatalog.text(en, language: .simplifiedChinese) == zh)
    }
    precondition(TranslationCatalog.text("%@ 小时额度", args: ["5"], language: .english) == "5-hour limit")
    precondition(TranslationCatalog.text("5-hour limit", language: .simplifiedChinese) == "5 小时额度")
    precondition(TranslationCatalog.text("%@ 次可用", args: ["3"], language: .english) == "3 available")
    precondition(TranslationCatalog.fill("%@ has %@%", ["a%@b", "10"]) == "a%@b has 10%")
    precondition(TranslationCatalog.text("额度读取暂不可用：Codex 连接未建立。", language: .english) == "Quota temporarily unavailable: Codex is not connected.")
}
