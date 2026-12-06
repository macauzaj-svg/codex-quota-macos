import AppKit
import UserNotifications
import CryptoKit

struct QuotaAlertRecord: Codable {
    var resetsAt: Double?
    var fired: Set<Int> = []
    var touchedAt: Double
}
struct QuotaAlertEvent {
    let title: String
    let remaining: Double
    let threshold: Int
    var message: String {
        let amount = remaining == 0 ? L("已用尽") : L("剩余 %@%", String(format: "%.0f", remaining))
        return L("%@%@（提醒阈值 %@%）", title, amount, String(threshold))
    }
}
// Pure policy: persisted per hashed user/workspace, bucket and window; no email or token.
struct QuotaAlertLedger: Codable {
    var records: [String: QuotaAlertRecord] = [:]
    mutating func evaluate(scope: AccountScope, snapshot: QuotaSnapshot, now: Date) -> [QuotaAlertEvent] {
        let bucket = snapshot.buckets["codex"] ?? snapshot.rateLimits
        var events: [QuotaAlertEvent] = []
        for (role, candidate) in [("primary", bucket.primary), ("secondary", bucket.secondary)] {
            guard let window = candidate, window.usedPercent.isFinite else { continue }
            if let reset = window.resetsAt, !reset.isFinite || reset <= now.timeIntervalSince1970 { continue }
            let identity = scope.storageKey + "|" + (bucket.limitId ?? "codex") + "|" + role + "|" + String(window.windowDurationMins ?? 0)
            let key = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
            var record = records[key] ?? QuotaAlertRecord(resetsAt: window.resetsAt, touchedAt: now.timeIntervalSince1970)
            if let old = record.resetsAt, let new = window.resetsAt, abs(new - old) > 60 { record.fired = [] }
            // An official/manual reset can restore quota without changing its deadline.
            // Hysteresis avoids rearming on small fluctuations around 20%.
            if window.remaining > 25 { record.fired = [] }
            record.resetsAt = window.resetsAt
            record.touchedAt = now.timeIntervalSince1970
            if let threshold = [10, 20].first(where: { window.remaining <= Double($0) && !record.fired.contains($0) }) {
                events.append(QuotaAlertEvent(title: window.title, remaining: window.remaining, threshold: threshold))
                // First reading at 8% sends one urgent alert, not both alerts together.
                record.fired.formUnion([10, 20].filter { $0 >= threshold })
            }
            records[key] = record
        }
        records = Dictionary(uniqueKeysWithValues: records.filter { now.timeIntervalSince1970 - $0.value.touchedAt < 90 * 86400 }
            .sorted { $0.value.touchedAt > $1.value.touchedAt }.prefix(64).map { ($0.key, $0.value) })
        return events
    }
}

final class LowQuotaNotifications: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private var ledger: QuotaAlertLedger
    private var generation = 0
    private var sending = false
    private var authorizationPending = false
    private(set) var enabled: Bool
    private(set) var permissionLabel = L("通知权限：待检查")
    var onChange: (() -> Void)?
    var onOpen: (() -> Void)?
    var onNotice: ((String) -> Void)?
    var onEvaluate: (() -> Void)?
    override init() {
        enabled = UserDefaults.standard.bool(forKey: "lowQuota.enabled.v1")
        ledger = UserDefaults.standard.data(forKey: "lowQuota.ledger.v1").flatMap { try? JSONDecoder().decode(QuotaAlertLedger.self, from: $0) } ?? QuotaAlertLedger()
        super.init()
        center.delegate = self
    }
    func refreshPermission() {
        center.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                guard let self else { return }
                switch settings.authorizationStatus {
                case .authorized, .provisional: self.permissionLabel = L("通知权限：已允许")
                case .denied: self.permissionLabel = L("通知权限：被系统关闭，点击设置…")
                default: self.permissionLabel = L("通知权限：尚未授权，点击设置…")
                }
                self.onChange?()
            }
        }
    }
    func toggle() {
        guard !authorizationPending else { onNotice?(L("正在等待 macOS 通知授权；若未看到提示，可在系统设置 → 通知 → Pipit中允许通知。")); return }
        if enabled {
            enabled = false; defaults.set(false, forKey: "lowQuota.enabled.v1")
            invalidateContext(); onChange?(); return
        }
        authorizationPending = true
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.authorizationPending = false
                self.enabled = granted
                self.defaults.set(granted, forKey: "lowQuota.enabled.v1")
                if granted { self.onNotice?(L("低额度提醒已开启：剩余 20% 和 10% 时通知，每档每周期一次。")) }
                else {
                    let detail = error.map { "（\(($0 as NSError).domain):\(($0 as NSError).code)）" } ?? ""
                    self.onNotice?(L("系统暂未允许通知。请到系统设置 → 通知 → Pipit中允许通知，再开启提醒。") + detail)
                }
                self.refreshPermission(); self.onChange?()
                if granted { self.onEvaluate?() }
            }
        }
    }
    func invalidateContext() {
        generation += 1; sending = false
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
    func evaluate(state: AccountState, fresh: Bool, stillCurrent: @escaping () -> Bool) {
        guard enabled, fresh, state.status == .signedIn, let scope = state.scope,
              state.credentialStamp == AuthSourceStamp.current(), let snapshot = state.snapshot, !sending else { return }
        let token = generation
        sending = true
        center.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                guard self.enabled, stillCurrent(), settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { self.sending = false; return }
                var next = self.ledger
                let events = next.evaluate(scope: scope, snapshot: snapshot, now: Date())
                guard !events.isEmpty else { self.ledger = next; self.saveLedger(); self.sending = false; return }
                let content = UNMutableNotificationContent()
                content.title = L("Pipit · 额度不足")
                content.body = events.map(\.message).joined(separator: L("；")) + L("。点击查看剩余额度和恢复时间。")
                content.sound = .default
                let identifier = "low-quota-" + UUID().uuidString
                let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
                self.center.add(request) { [weak self] error in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        guard self.generation == token, self.enabled, stillCurrent() else {
                            if self.generation == token { self.sending = false }
                            self.center.removePendingNotificationRequests(withIdentifiers: [identifier])
                            self.center.removeDeliveredNotifications(withIdentifiers: [identifier]); return
                        }
                        self.sending = false
                        if let error { self.onNotice?(L("额度提醒发送失败：") + error.localizedDescription) }
                        else { self.ledger = next; self.saveLedger() }
                    }
                }
            }
        }
    }
    private func saveLedger() {
        if let data = try? JSONEncoder().encode(ledger) { defaults.set(data, forKey: "lowQuota.ledger.v1") }
    }
    func sendTest() {
        center.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.enabled, settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                    self.onNotice?(L("请先开启低额度提醒并允许 macOS 通知。")); return
                }
                let content = UNMutableNotificationContent()
                content.title = L("Pipit · 测试提醒")
                content.body = L("通知已就绪。余量低至 20% 和 10% 时会提醒你；这条测试不会修改额度或消耗重置机会。")
                content.sound = .default
                self.center.add(UNNotificationRequest(identifier: "low-quota-test", content: content, trigger: nil)) { [weak self] error in
                    DispatchQueue.main.async {
                        if let error { self?.onNotice?(L("测试提醒发送失败：") + error.localizedDescription) }
                        else { self?.onNotice?(L("测试提醒已交给 macOS。若未见横幅，请检查系统通知设置及专注模式。")) }
                    }
                }
            }
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in self?.onOpen?(); completionHandler() }
    }
}
