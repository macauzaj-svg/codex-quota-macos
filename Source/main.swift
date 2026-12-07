import AppKit
import SwiftUI
import Foundation
import Darwin

struct QuotaWindow: Decodable {
    let usedPercent: Double
    let windowDurationMins: Int?
    let resetsAt: Double?
    var remaining: Double { max(0, min(100, 100 - usedPercent)) }
    var title: String {
        guard let m = windowDurationMins else { return L("用量窗口") }
        if m == 10080 { return L("每周额度") }
        if m % 1440 == 0 { return L("%@ 天额度", String(m / 1440)) }
        if m % 60 == 0 { return L("%@ 小时额度", String(m / 60)) }
        return L("%@ 分钟额度", String(m))
    }
}
struct CreditBalance: Decodable { let hasCredits: Bool; let unlimited: Bool; let balance: String? }
struct QuotaBucket: Decodable {
    let limitId: String?
    let limitName: String?
    let primary: QuotaWindow?
    let secondary: QuotaWindow?
    let credits: CreditBalance?
    let planType: String?
    let spendControlReached: Bool?
    let rateLimitReachedType: String?
}
struct ResetCredit: Decodable {
    let id: String
    let resetType: String
    let status: String
    let expiresAt: Double?
    let title: String?
    let description: String?
}
struct ResetSummary: Decodable { let availableCount: Int; let credits: [ResetCredit]? }
struct QuotaSnapshot: Decodable {
    let ordinaryUsageAllowed: Bool?
    let rateLimits: QuotaBucket
    let rateLimitsByLimitId: [String: QuotaBucket]?
    let rateLimitResetCredits: ResetSummary?
    let accountId: String?
    var buckets: [String: QuotaBucket] {
        if let b = rateLimitsByLimitId, !b.isEmpty { return b }
        return [rateLimits.limitId ?? "codex": rateLimits]
    }
    var resetCount: Int { rateLimitResetCredits?.availableCount ?? 0 }
}
enum WidgetError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(m) = self { return m }; return nil }
}

// JSONL stdio protocol from the installed Codex CLI. Credentials stay inside Codex.
final class CodexConnection {
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private let condition = NSCondition()
    private var buffer = Data()
    private var responses: [Int: [String: Any]] = [:]
    private var ended = false
    private var generation = UUID()
    private var nextID = 0
    static func executable() throws -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [ProcessInfo.processInfo.environment["CODEX_WIDGET_CLI"],
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            "/Applications/Codex.app/Contents/Resources/codex", "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex", "\(home)/.local/bin/codex"]
        for path in candidates.compactMap({ $0 }) where FileManager.default.isExecutableFile(atPath: path) { return path }
        throw WidgetError.message(L("未找到 Codex CLI。请安装 Codex，或设置 CODEX_WIDGET_CLI 后启动。"))
    }
    private func start() throws {
        if process?.isRunning == true { return }
        stop()
        let generation = UUID()
        condition.lock(); self.generation = generation; ended = false; buffer = Data(); responses = [:]; condition.unlock()
        let p = Process(), stdinPipe = Pipe(), stdoutPipe = Pipe()
        p.executableURL = URL(fileURLWithPath: try Self.executable())
        p.arguments = ["app-server", "--stdio"]
        p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        p.standardInput = stdinPipe; p.standardOutput = stdoutPipe; p.standardError = FileHandle.nullDevice
        // A CLI restart can close stdin between requests. Keep EPIPE throwable
        // instead of allowing SIGPIPE to terminate the entire menu-bar app.
        guard fcntl(stdinPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        input = stdinPipe.fileHandleForWriting; output = stdoutPipe.fileHandleForReading
        let out = stdoutPipe.fileHandleForReading
        out.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self else { return }
            self.condition.lock()
            guard self.generation == generation else { self.condition.unlock(); return }
            if data.isEmpty { self.ended = true; handle.readabilityHandler = nil }
            else {
                self.buffer.append(data)
                while let newline = self.buffer.firstIndex(of: 10) {
                    let line = self.buffer.prefix(upTo: newline)
                    self.buffer.removeSubrange(...newline)
                    if let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any], let id = json["id"] as? Int, json["result"] != nil || json["error"] != nil {
                        self.responses[id] = json
                    }
                }
            }
            self.condition.broadcast(); self.condition.unlock()
        }
        process = p
        do {
            try p.run()
            _ = try request("initialize", params: ["clientInfo": ["name": "codex_quota_widget", "title": "Pipit", "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"], "capabilities": ["experimentalApi": true, "requestAttestation": false]])
            try send(["method": "initialized"])
        } catch { stop(); throw error }
    }
    private func send(_ object: [String: Any]) throws {
        var data = try JSONSerialization.data(withJSONObject: object); data.append(10)
        guard let input else { throw WidgetError.message(L("Codex 连接未建立。")) }
        try input.write(contentsOf: data)
    }
    private func request(_ method: String, params: [String: Any]? = nil) throws -> Data {
        nextID += 1; let id = nextID
        var message: [String: Any] = ["id": id, "method": method]
        if let params { message["params"] = params }
        try send(message)
        condition.lock()
        let deadline = Date().addingTimeInterval(25)
        while responses[id] == nil && !ended {
            if !condition.wait(until: deadline) { break }
        }
        let response = responses.removeValue(forKey: id)
        condition.unlock()
        guard let response else { throw WidgetError.message(L("Codex 连接中断或查询超时。请检查登录状态和网络后刷新。")) }
        if let error = response["error"] as? [String: Any] {
            throw WidgetError.message(error["message"] as? String ?? L("Codex 接口返回错误。"))
        }
        guard let result = response["result"] else { throw WidgetError.message(L("Codex 返回了无法识别的响应。")) }
        return try JSONSerialization.data(withJSONObject: result)
    }
    func readCurrentAccount() throws -> CodexAccountResponse {
        stop()
        try start()
        let metadata = try? JSONDecoder().decode(CodexAccountResponse.self, from: request("account/read", params: ["refreshToken": false]))
        if let resolved = CodexAccountResolver.resolve(metadata: metadata, sessions: nil, quota: nil) { return resolved }
        // Metadata can be incomplete even when the quota/reset service remains authenticated.
        let sessions = try? JSONDecoder().decode(CodexSessions.self, from: request("accountSession/list", params: ["refreshWorkspaceMetadata": false]))
        let quota = try? read()
        if let resolved = CodexAccountResolver.resolve(metadata: metadata, sessions: sessions, quota: quota) { return resolved }
        if let quota { throw AccountReadFailure.unverifiedQuota(quota) }
        struct AuthStatus: Decodable { let authMethod: String? }
        try? start()
        let auth = try? JSONDecoder().decode(AuthStatus.self, from: request("getAuthStatus", params: ["includeToken": false, "refreshToken": false]))
        if CodexAccountResolver.confirmsLogout(metadata: metadata, sessions: sessions, quota: nil, authKnownAbsent: auth != nil && auth?.authMethod == nil) { throw AccountReadFailure.signedOut }
        throw AccountReadFailure.unavailable
    }
    func read() throws -> QuotaSnapshot {
        do { try start(); return try JSONDecoder().decode(QuotaSnapshot.self, from: request("account/rateLimits/read")) }
        catch { stop(); throw error }
    }
    func consume(key: String, creditID: String?) throws -> String {
        try start()
        var params: [String: Any] = ["idempotencyKey": key]
        if let creditID { params["creditId"] = creditID }
        let data = try request("account/rateLimitResetCredit/consume", params: params)
        struct Result: Decodable { let outcome: String }
        return try JSONDecoder().decode(Result.self, from: data).outcome
    }
    func stop() {
        condition.lock(); generation = UUID(); condition.unlock()
        output?.readabilityHandler = nil
        try? input?.close()
        if process?.isRunning == true { process?.terminate() }
        process = nil; input = nil; output = nil
    }
    deinit { stop() }
}

final class QuotaModel: ObservableObject {
    @Published private(set) var state = AccountState()
    @Published var updatedAt: Date?
    @Published var error: String?
    @Published var notice: String?
    @Published private(set) var work = QuotaWorkState()
    var busy: Bool { work.busy }
    var showsProgress: Bool { work.foreground || (snapshot == nil && busy) }
    var refreshDisabled: Bool { work.blocksActions }
    var progressLabel: String { work.resetting ? L("正在核对并重置额度…") : L("核对当前账户与额度…") }
    @Published var selected = "codex"
    @Published var pinned = false
    @Published var autoHideEnabled = true
    @Published var lowQuotaAlertsEnabled = false
    @Published var now = Date()
    var onUpdate: (() -> Void)?
    private let client = CodexConnection()
    private let queue = DispatchQueue(label: "CodexQuota.connection")
    private var ticker: Timer?
    private var nextAccountPoll = Date.distantPast
    private var nextQuotaPoll = Date.distantPast
    private var observedStamp = AuthSourceStamp.current()
    var snapshot: QuotaSnapshot? { state.snapshot }
    var accountKey: String? { state.account?.selectionKey }
    var accountSubtitle: String {
        if let account = state.account { return account.subtitle }
        switch state.status {
        case .checking: return L("正在核对 Codex 账户")
        case .signedIn: return L("当前 Codex 账户")
        case .signedOut: return L("未检测到 Codex 登录")
        case .unavailable: return snapshot == nil ? L("账户信息暂不可用") : L("账户身份待确认")
        }
    }
    var synchronizationLabel: String {
        switch state.status {
        case .signedIn: return L("账户已登录 · 额度待刷新")
        case .signedOut: return L("未检测到登录")
        case .unavailable: return L("账户核对暂不可用")
        case .checking: return L("正在核对当前账户")
        }
    }
    var accountDetail: String { [state.account?.account?.email, state.account?.account?.workspaceName].compactMap { $0 }.joined(separator: " · ") }
    var bucket: QuotaBucket? { snapshot?.buckets[selected] ?? snapshot?.rateLimits }
    var fresh: Bool { error == nil && state.credentialStamp == AuthSourceStamp.current() && updatedAt.map { now.timeIntervalSince($0) < 75 } == true }
    var resetDataTrusted: Bool {
        state.canOfferReset(stamp: AuthSourceStamp.current(), recentlyRead: updatedAt.map { now.timeIntervalSince($0) < 75 } == true)
    }
    var canReset: Bool { resetDataTrusted && !work.blocksActions }
    init() {
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            let stamp = AuthSourceStamp.current()
            if stamp != self.observedStamp {
                self.observedStamp = stamp
                self.clearAccount(message: nil)
                self.nextAccountPoll = .distantPast; self.nextQuotaPoll = .distantPast
            }
            if self.now >= self.nextAccountPoll && !self.busy { self.poll(forceQuota: false) }
            self.onUpdate?()
        }
    }
    private func clearAccount(message: String?, status: AccountStatus = .checking) {
        state.invalidate(status: status); updatedAt = nil; selected = "codex"; notice = nil; error = message
        onUpdate?()
    }
    func start() { poll(forceQuota: true) }
    func refresh() {
        if busy { work.requestRefresh(); return }
        poll(forceQuota: true, manual: true)
    }
    private func finishPoll(retry: Bool = false) {
        let next = work.finish()
        if retry { nextAccountPoll = .distantPast; nextQuotaPoll = .distantPast }
        switch next {
        case .reset(let intent): reset(intent: intent)
        case .manualRefresh: poll(forceQuota: true, manual: true)
        case .none: if retry { poll(forceQuota: true) }
        }
        onUpdate?()
    }
    private func poll(forceQuota: Bool, manual: Bool = false) {
        guard work.begin(manual ? .manualRefresh : .background) else { return }
        let revision = state.revision
        let previousKey = accountKey
        let quotaDue = forceQuota || snapshot == nil || Date() >= nextQuotaPoll
        nextAccountPoll = Date().addingTimeInterval(5)
        queue.async {
            let stamp = AuthSourceStamp.current()
            var verifiedAccount: CodexAccountResponse?
            do {
                let account = try self.client.readCurrentAccount()
                guard let key = account.selectionKey else { throw AccountReadFailure.unavailable }
                verifiedAccount = account
                let needsQuota = quotaDue || key != previousKey
                DispatchQueue.main.async {
                    guard self.state.revision == revision, AuthSourceStamp.current() == stamp else { return }
                    if self.accountKey != key { self.updatedAt = nil; self.notice = nil; self.selected = "codex" }
                    self.state.acceptAccount(account, revision: revision)
                    self.onUpdate?()
                }
                var quota: QuotaSnapshot?
                if needsQuota {
                    quota = try self.client.read()
                    // A second fresh session catches a switch that happened during the network read.
                    let after = try self.client.readCurrentAccount()
                    guard after.selectionKey == key else { verifiedAccount = nil; throw WidgetError.message(L("Codex 账户正在切换，正在重新读取。")) }
                }
                guard AuthSourceStamp.current() == stamp else { throw WidgetError.message(L("Codex 登录状态已更新，正在重新读取。")) }
                let receivedQuota = quota
                DispatchQueue.main.async {
                    guard self.state.revision == revision else { self.finishPoll(retry: true); return }
                    guard AuthSourceStamp.current() == stamp else {
                        self.clearAccount(message: nil); self.finishPoll(retry: true); return
                    }
                    self.state.acceptAccount(account, revision: revision)
                    if let quota = receivedQuota {
                        self.state.acceptQuota(quota, accountKey: key, stamp: stamp, revision: revision)
                        self.updatedAt = Date(); self.error = nil
                        self.nextQuotaPoll = Date().addingTimeInterval(30)
                        if quota.buckets[self.selected] == nil { self.selected = quota.buckets.keys.sorted().first ?? "codex" }
                    }
                    self.nextAccountPoll = Date().addingTimeInterval(5)
                    self.finishPoll()
                }
            } catch {
                let message = error.localizedDescription
                let identityFailure = error as? AccountReadFailure
                let verified = verifiedAccount
                self.client.stop()
                DispatchQueue.main.async {
                    guard self.state.revision == revision else { self.finishPoll(retry: true); return }
                    if case .unverifiedQuota(let quota)? = identityFailure, AuthSourceStamp.current() == stamp {
                        self.clearAccount(message: message, status: .unavailable)
                        self.state.acceptUnverifiedQuota(quota, stamp: stamp, revision: self.state.revision)
                        self.updatedAt = Date()
                    } else if self.state.preserveVerifiedAccount(afterFailure: verified, stamp: stamp, currentStamp: AuthSourceStamp.current()) {
                        self.error = L("额度读取暂不可用：") + message
                    } else {
                        let status: AccountStatus
                        if case .signedOut? = identityFailure { status = .signedOut } else { status = .unavailable }
                        self.clearAccount(message: message, status: status)
                    }
                    self.nextAccountPoll = Date().addingTimeInterval(5); self.nextQuotaPoll = .distantPast
                    self.finishPoll()
                }
            }
        }
    }
    func makeResetIntent() -> ResetIntent? {
        guard canReset, let scope = state.scope, let stamp = state.credentialStamp else { return nil }
        return ResetIntent(scope: scope, revision: state.revision, credentialStamp: stamp, availableCount: snapshot?.resetCount ?? 0, accountLabel: accountSubtitle)
    }
    func reset(intent: ResetIntent) {
        guard !work.blocksActions else { return }
        guard intent.matches(state, currentStamp: AuthSourceStamp.current()), resetDataTrusted else {
            notice = L("账户或登录状态已变化，请刷新并重新确认重置。"); return
        }
        if busy {
            work.requestReset(intent)
            notice = nil
            return
        }
        guard work.begin(.resetting) else { return }
        notice = nil
        let revision = state.revision
        queue.async {
            do {
                let stamp = AuthSourceStamp.current()
                guard stamp == intent.credentialStamp else { throw WidgetError.message(L("登录状态已改变，请重新确认。")) }
                let account = try self.client.readCurrentAccount()
                let quota = try self.client.read()
                let after = try self.client.readCurrentAccount()
                guard account.selectionKey == after.selectionKey,
                      let owner = after.ownerKey, let workspace = quota.accountId,
                      AccountScope(owner: owner, workspace: workspace) == intent.scope,
                      AuthSourceStamp.current() == stamp else { throw WidgetError.message(L("账户已切换，本次重置已取消。")) }
                guard quota.resetCount > 0 else { throw WidgetError.message(L("当前账户没有可用重置次数。")) }
                let defaults = UserDefaults.standard
                let scope = intent.scope.storageKey
                let keyName = "pendingReset.v2.\(scope)", creditName = "pendingResetCredit.v2.\(scope)"
                let existing = defaults.string(forKey: keyName)
                let key = existing ?? UUID().uuidString
                let credit = existing != nil ? defaults.string(forKey: creditName) : quota.rateLimitResetCredits?.credits?.first(where: {
                    $0.status == "available" && $0.resetType == "codexRateLimits" && ($0.expiresAt == nil || $0.expiresAt! > Date().timeIntervalSince1970)
                })?.id
                defaults.set(key, forKey: keyName)
                if let credit { defaults.set(credit, forKey: creditName) }
                guard AuthSourceStamp.current() == stamp else { throw WidgetError.message(L("登录状态已改变，本次重置已取消。")) }
                let outcome = try self.client.consume(key: key, creditID: credit)
                let messages = ["reset": L("额度已重置。"), "nothingToReset": L("当前无需重置。"), "noCredit": L("没有可用重置券。"), "alreadyRedeemed": L("这次重置已处理，请查看最新额度。")]
                guard let message = messages[outcome] else { throw WidgetError.message(L("重置结果未知，请先在 Codex 中核对；重试会沿用同一请求编号。")) }
                defaults.removeObject(forKey: keyName); defaults.removeObject(forKey: creditName)
                DispatchQueue.main.async {
                    guard self.state.revision == revision, AuthSourceStamp.current() == stamp else { self.work.finish(); self.poll(forceQuota: true); return }
                    self.notice = message; self.work.finish(); self.refresh()
                }
            } catch {
                let message = error.localizedDescription
                self.client.stop()
                DispatchQueue.main.async {
                    self.work.finish()
                    guard self.state.revision == revision else { self.poll(forceQuota: true); return }
                    self.error = L("重置未确认：%@", message)
                    self.nextAccountPoll = .distantPast; self.nextQuotaPoll = .distantPast
                }
            }
        }
    }
}

func countdown(_ timestamp: Double?, now: Date) -> String {
    guard let timestamp else { return L("重置时间未提供") }
    let seconds = max(0, Int(timestamp - now.timeIntervalSince1970))
    if seconds == 0 { return L("等待服务端更新") }
    let d = seconds / 86400, h = seconds % 86400 / 3600, m = seconds % 3600 / 60
    if d > 0 { return L("%@天 %@小时后重置", String(d), String(h)) }
    if h > 0 { return L("%@小时 %@分钟后重置", String(h), String(m)) }
    return L("%@分 %@秒后重置", String(m), String(seconds % 60))
}
struct QuotaActionStyle: ButtonStyle {
    let colors: QuotaColors
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, QuotaTheme.s2)
            .frame(height: QuotaTheme.elementSm)
            .foregroundStyle(enabled ? (primary ? colors.onAccent : colors.textPrimary) : colors.textDisabled)
            .background(enabled && primary ? colors.accent : colors.neutral, in: RoundedRectangle(cornerRadius: QuotaTheme.element))
            .overlay(RoundedRectangle(cornerRadius: QuotaTheme.element).fill(configuration.isPressed && enabled ? colors.overlayPressed : .clear))
            .contentShape(RoundedRectangle(cornerRadius: QuotaTheme.element))
    }
}
struct WindowCard: View {
    @ObservedObject private var localization = AppLocalization.shared
    let quota: QuotaWindow
    let fresh: Bool
    let now: Date
    let colors: QuotaColors
    var color: Color { !fresh ? colors.textDisabled : quota.remaining <= 10 ? colors.textWarning : colors.accent }
    var body: some View {
        VStack(alignment: .leading, spacing: QuotaTheme.s2) {
            Text(quota.title).font(.system(size: 13, weight: .medium)).foregroundStyle(colors.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.0f", quota.remaining)).font(.system(size: 39, weight: .regular)).monospacedDigit()
                Text("%").font(.system(size: 16)).foregroundStyle(colors.textSecondary)
                Spacer(minLength: 0)
            }.foregroundStyle(fresh ? colors.textPrimary : colors.textSecondary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(colors.track.opacity(0.4))
                    Capsule().fill(color).frame(width: max(0, proxy.size.width * quota.remaining / 100))
                }
            }.frame(height: QuotaTheme.s1)
            VStack(alignment: .leading, spacing: QuotaTheme.s1) {
                Text(fresh ? L("可用余额") : L("上次可用余额")).font(.system(size: 10)).foregroundStyle(colors.textSecondary)
                Text(countdown(quota.resetsAt, now: now)).font(.system(size: 10)).foregroundStyle(colors.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .help(quota.resetsAt.map { localizedDate(Date(timeIntervalSince1970: $0), dateStyle: .medium, timeStyle: .medium) } ?? L("重置时间未提供"))
            }
        }
        .padding(QuotaTheme.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.backgroundCard, in: RoundedRectangle(cornerRadius: QuotaTheme.container))
        .overlay(RoundedRectangle(cornerRadius: QuotaTheme.container).strokeBorder(colors.border, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("%@，%@ %@%，%@", quota.title, fresh ? L("剩余") : L("上次剩余"), String(Int(quota.remaining)), countdown(quota.resetsAt, now: now)))
    }
}
struct WidgetView: View {
    @ObservedObject private var localization = AppLocalization.shared
    @ObservedObject var model: QuotaModel
    let pin: () -> Void
    let focusForInteraction: () -> Void
    let toggleAlerts: () -> Void
    let testAlert: () -> Void
    let notificationSettings: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var confirming = false
    @State private var resetIntent: ResetIntent?
    private var colors: QuotaColors { QuotaTheme.colors(scheme) }
    private static let settingsIcon: NSImage = {
        // Native Menu labels use NSImage's point size, not SwiftUI's frame.
        // Copy the application image so menu sizing cannot mutate the shared icon.
        let bundled = Bundle.main.url(forResource: "PipitPearl", withExtension: "icns").flatMap { NSImage(contentsOf: $0) }
        let image = (bundled ?? NSApp.applicationIconImage).copy() as! NSImage
        image.size = NSSize(width: 40, height: 40)
        return image
    }()
    var body: some View {
        VStack(alignment: .leading, spacing: QuotaTheme.s3) {
            HStack(spacing: QuotaTheme.s2) {
                Menu { settingsMenu } label: {
                    Image(nsImage: Self.settingsIcon)
                        .frame(width: 40, height: 40)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
                .accessibilityLabel(L("设置：语言与提醒"))
                .help(L("点击图标设置语言与提醒"))
                .contextMenu { settingsMenu }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Pipit").font(.system(size: 20, weight: .semibold))
                    Text(model.accountSubtitle).font(.system(size: 10)).foregroundStyle(colors.textSecondary).lineLimit(1).help(model.accountDetail)
                }
                Spacer()
                if let plan = model.bucket?.planType {
                    Text(plan.uppercased()).font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 9).padding(.vertical, QuotaTheme.s1)
                        .background(colors.accentMuted, in: Capsule())
                }
                Button(action: pin) { Image(systemName: model.pinned ? "pin.fill" : "pin").frame(width: 12) }
                    .buttonStyle(QuotaActionStyle(colors: colors, primary: model.pinned))
                    .accessibilityLabel(pinHint)
                    .accessibilityValue(model.pinned ? L("已固定") : L("未固定"))
                    .help(pinHint)
            }
            HStack(spacing: QuotaTheme.s1) {
                Circle().fill(model.fresh ? colors.accent : colors.textWarning).frame(width: 6, height: 6).accessibilityHidden(true)
                Text(model.fresh ? permission : model.synchronizationLabel)
                Spacer()
                Text(model.updatedAt.map { L("同步于 ") + localizedDate($0, dateStyle: .none, timeStyle: .short) } ?? L("正在连接"))
                    .lineLimit(1)
                Button { focusForInteraction(); model.refresh() } label: {
                    ZStack {
                        if model.showsProgress { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium)) }
                    }
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.refreshDisabled)
                .accessibilityLabel(L("刷新额度"))
                .accessibilityValue(model.showsProgress ? model.progressLabel : L("额度每 30 秒自动同步，切换账户时自动更新；点击立即刷新。"))
                .help(model.showsProgress ? model.progressLabel : L("额度每 30 秒自动同步，切换账户时自动更新；点击立即刷新。"))
            }.font(.system(size: 10)).foregroundStyle(colors.textSecondary)
            if let snapshot = model.snapshot, snapshot.buckets.count > 1 {
                Picker(L("额度类型"), selection: $model.selected) {
                    ForEach(snapshot.buckets.keys.sorted(), id: \.self) { key in Text(snapshot.buckets[key]?.limitName ?? key).tag(key) }
                }.font(.caption)
            }
            if let bucket = model.bucket {
                HStack(alignment: .top, spacing: QuotaTheme.s2) {
                    if let primary = bucket.primary { WindowCard(quota: primary, fresh: model.fresh, now: model.now, colors: colors) }
                    if let secondary = bucket.secondary { WindowCard(quota: secondary, fresh: model.fresh, now: model.now, colors: colors) }
                }
                if bucket.primary == nil && bucket.secondary == nil { Text(L("此账户未提供额度窗口")).font(.system(size: 13)).foregroundStyle(colors.textSecondary).padding(.vertical, QuotaTheme.s3) }
                if let credits = bucket.credits, credits.hasCredits || credits.balance != nil || credits.unlimited {
                    HStack { Text(L("额外点数")); Spacer(); Text(credits.unlimited ? L("不限量") : credits.balance ?? L("未提供余额")) }.font(.system(size: 13)).foregroundStyle(colors.textSecondary)
                }
                if bucket.spendControlReached == true { Text(L("已达到支出控制上限")).font(.system(size: 13)).foregroundStyle(colors.textWarning) }
            } else if model.error == nil {
                HStack { Spacer(); ProgressView().controlSize(.small); Text(L("读取官方账户额度…")); Spacer() }
                    .font(.system(size: 13)).foregroundStyle(colors.textSecondary).padding(.vertical, 60)
            }
            Rectangle().fill(colors.border).frame(height: 1)
            VStack(alignment: .leading, spacing: QuotaTheme.s2) {
                HStack {
                    Label(L("官方额度重置"), systemImage: "arrow.counterclockwise").font(.system(size: 13, weight: .medium))
                    Spacer()
                    Text(L("%@ 次可用", model.snapshot?.rateLimitResetCredits.map { String($0.availableCount) } ?? "—"))
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 9).padding(.vertical, QuotaTheme.s1)
                        .background(colors.accentMuted, in: Capsule())
                        .accessibilityLabel(L("可用重置 %@ 次", String(model.snapshot?.resetCount ?? 0)))
                }
                Text(L("恢复每周及 5 小时额度，使用时消耗 1 次机会。"))
                    .font(.system(size: 10)).foregroundStyle(colors.textSecondary)
                Button { guard let intent = model.makeResetIntent() else { return }; resetIntent = intent; focusForInteraction(); confirming = true } label: {
                    HStack { Spacer(); Text(L("重置额度")); Image(systemName: "arrow.up.right"); Spacer() }
                }.buttonStyle(QuotaActionStyle(colors: colors, primary: true)).disabled(!model.canReset)
            }
            if let error = model.error {
                Label { Text(L(error)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.circle") }
                    .font(.system(size: 10)).foregroundStyle(colors.textWarning)
            }
            if let notice = model.notice { Text(L(notice)).font(.system(size: 13)).foregroundStyle(colors.textSecondary) }
        }
        .padding(QuotaTheme.s3).frame(width: 384)
        .foregroundStyle(colors.textPrimary).background(colors.backgroundBody)
        .tint(colors.accent)
        .environment(\.locale, localization.locale)
        .alert(L("使用 1 次官方重置机会？"), isPresented: $confirming) {
            Button(L("取消"), role: .cancel) {}
            Button(L("确认重置")) { if let resetIntent { model.reset(intent: resetIntent) } }
        } message: {
            Text(L("账户：%@。将恢复每周及 5 小时额度，并可能消耗 1 次重置机会。当前剩余 %@ 次。", resetIntent?.accountLabel ?? L("当前账户"), String(resetIntent?.availableCount ?? 0)))
        }
        .onChange(of: model.accountKey) { _ in
            if let resetIntent, resetIntent.scope != model.state.scope { confirming = false; self.resetIntent = nil }
        }
    }
    @ViewBuilder private var settingsMenu: some View {
        Button(model.lowQuotaAlertsEnabled ? L("关闭低额度提醒") : L("开启低额度提醒（20% / 10%）"), action: toggleAlerts)
        Button(L("发送测试提醒"), action: testAlert)
        Button(L("系统通知设置…"), action: notificationSettings)
        Divider()
        Menu(L("语言")) {
            ForEach(AppLanguage.allCases, id: \.rawValue) { language in
                Button { AppLocalization.shared.select(language) } label: {
                    if localization.selection == language { Label(language.title, systemImage: "checkmark") }
                    else { Text(language.title) }
                }
            }
        }
    }
    var permission: String {
        switch model.snapshot?.ordinaryUsageAllowed { case true?: return L("官方状态：可使用"); case false?: return L("官方状态：额度受限"); default: return L("使用权限状态未知") }
    }
    var pinHint: String {
        if model.pinned { return model.autoHideEnabled ? L("取消固定，恢复自动隐藏") : L("取消窗口置顶") }
        return model.autoHideEnabled ? L("固定展开并置顶，暂停自动隐藏") : L("置顶窗口")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = QuotaModel()
    var window: NSWindow!
    var statusItem: NSStatusItem!
    var drawer: EdgeDrawerController!
    var autoHideItem: NSMenuItem!
    var pinItem: NSMenuItem!
    private let quotaNotifications = LowQuotaNotifications()
    private var alertsItem: NSMenuItem!
    private var alertsPermissionItem: NSMenuItem!
    private var alertContext: String?
    private var lastAlertEvaluation: Date?
    private var languageObserver: NSObjectProtocol?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let url = Bundle.main.url(forResource: "PipitPearl", withExtension: "icns"), let icon = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = icon
        }
        let panel = DrawerWindow(contentRect: NSRect(x: 0, y: 0, width: 384, height: 480), styleMask: [.titled, .closable, .miniaturizable, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        window = panel
        window.title = "Pipit"; window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true; window.level = .floating
        window.backgroundColor = NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(QuotaTheme.colors(dark ? .dark : .light).backgroundBody)
        }
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = WidgetHostingView(rootView: WidgetView(model: model, pin: { [weak self] in
            self?.togglePinned()
        }, focusForInteraction: { [weak panel] in panel?.focusForInteraction() },
            toggleAlerts: { [weak self] in self?.toggleQuotaAlerts() },
            testAlert: { [weak self] in self?.testQuotaAlert() },
            notificationSettings: { [weak self] in self?.openNotificationSettings() }))
        window.contentView = host
        let size = host.fittingSize
        window.setContentSize(size)
        window.center()
        window.setFrameAutosaveName("CodexQuotaWidget")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureMenu()
        drawer = EdgeDrawerController(window: window)
        drawer.onBehaviorChange = { [weak self] behavior in
            self?.autoHideItem.state = behavior.autoHide ? .on : .off
            self?.pinItem.state = behavior.pinned ? .on : .off
            self?.model.pinned = behavior.pinned
            self?.model.autoHideEnabled = behavior.autoHide && behavior.docked
        }
        autoHideItem.state = drawer.enabled ? .on : .off
        pinItem.state = drawer.pinned ? .on : .off
        model.pinned = drawer.pinned
        model.autoHideEnabled = drawer.usesEdgePresentation
        window.level = drawer.usesEdgePresentation || drawer.pinned ? .floating : .normal
        quotaNotifications.onChange = { [weak self] in
            guard let self else { return }
            self.model.lowQuotaAlertsEnabled = self.quotaNotifications.enabled
            self.alertsItem.state = self.quotaNotifications.enabled ? .on : .off
            self.alertsPermissionItem.title = L(self.quotaNotifications.permissionLabel)
        }
        quotaNotifications.onOpen = { [weak self] in self?.showWindow() }
        quotaNotifications.onNotice = { [weak self] message in self?.model.notice = message }
        quotaNotifications.onEvaluate = { [weak self] in self?.evaluateQuotaAlerts() }
        model.lowQuotaAlertsEnabled = quotaNotifications.enabled
        alertsItem.state = quotaNotifications.enabled ? .on : .off
        quotaNotifications.refreshPermission()
        languageObserver = NotificationCenter.default.addObserver(forName: AppLocalization.didChange, object: nil, queue: .main) { [weak self] _ in self?.applyLanguage() }
        model.onUpdate = { [weak self] in self?.updateStatus() }
        updateStatus()
        if drawer.enabled { drawer.reposition(); drawer.reveal(grace: 3) }
        else { drawer.reveal(grace: 3) }
        model.start()
    }
    private func configureMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: L("显示额度小窗"), action: #selector(showWindow), keyEquivalent: "")
        menu.addItem(withTitle: L("刷新额度"), action: #selector(refresh), keyEquivalent: "r")
        autoHideItem = menu.addItem(withTitle: L("边缘自动隐藏"), action: #selector(toggleAutoHide), keyEquivalent: "")
        pinItem = menu.addItem(withTitle: L("固定展开并置顶"), action: #selector(togglePinned), keyEquivalent: "")
        menu.addItem(withTitle: L("立即收起"), action: #selector(collapseToEdge), keyEquivalent: "")
        menu.addItem(withTitle: L("停靠到顶部"), action: #selector(dockTop), keyEquivalent: "")
        menu.addItem(withTitle: L("停靠到左侧"), action: #selector(dockLeft), keyEquivalent: "")
        menu.addItem(withTitle: L("停靠到右侧"), action: #selector(dockRight), keyEquivalent: "")
        menu.addItem(withTitle: L("停靠到鼠标所在屏幕"), action: #selector(moveToScreen), keyEquivalent: "")
        menu.addItem(.separator())
        let alertsMenu = NSMenu(title: L("低额度提醒"))
        alertsItem = alertsMenu.addItem(withTitle: L("开启提醒（20% / 10%）"), action: #selector(toggleQuotaAlerts), keyEquivalent: "")
        alertsMenu.addItem(withTitle: L("发送测试提醒"), action: #selector(testQuotaAlert), keyEquivalent: "")
        alertsPermissionItem = alertsMenu.addItem(withTitle: L("通知权限：待检查"), action: #selector(openNotificationSettings), keyEquivalent: "")
        for item in alertsMenu.items { item.target = self }
        let alertsRoot = menu.addItem(withTitle: L("低额度提醒"), action: nil, keyEquivalent: "")
        alertsRoot.submenu = alertsMenu
        menu.addItem(.separator())
        let languageMenu = NSMenu(title: L("语言"))
        for language in AppLanguage.allCases {
            let item = languageMenu.addItem(withTitle: language.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.representedObject = language.rawValue
            item.state = AppLocalization.shared.selection == language ? .on : .off
            item.target = self
        }
        let languageRoot = menu.addItem(withTitle: L("语言"), action: nil, keyEquivalent: "")
        languageRoot.submenu = languageMenu
        menu.addItem(.separator())
        menu.addItem(withTitle: L("退出 Pipit"), action: #selector(quit), keyEquivalent: "q")
        for item in menu.items { item.target = self }
        statusItem.menu = menu
        autoHideItem.state = drawer?.enabled == true ? .on : .off
        pinItem.state = drawer?.pinned == true ? .on : .off
        alertsItem.state = quotaNotifications.enabled ? .on : .off
        alertsPermissionItem.title = L(quotaNotifications.permissionLabel)
    }
    @objc private func selectLanguage(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let language = AppLanguage(rawValue: raw) {
            AppLocalization.shared.select(language)
        }
    }
    private func applyLanguage() {
        configureMenu()
        drawer.refreshLocalization()
        updateStatus()
    }
    func updateStatus() {
        let context = String(model.state.revision) + "|" + (model.accountKey ?? "") + "|" + (model.state.scope?.storageKey ?? "")
        if alertContext != context {
            alertContext = context; lastAlertEvaluation = nil
            quotaNotifications.invalidateContext()
        }
        if let updated = model.updatedAt, updated != lastAlertEvaluation, model.fresh {
            lastAlertEvaluation = updated
            evaluateQuotaAlerts()
        }
        let b = model.snapshot?.buckets["codex"] ?? model.bucket
        let values = [b?.primary, b?.secondary].compactMap { $0 }.map { String(format: "%.0f%%", $0.remaining) }
        statusItem.button?.title = "PP " + (model.fresh && !values.isEmpty ? values.joined(separator: " · ") : "—")
        statusItem.button?.toolTip = L("Codex 剩余额度：短窗口 · 长窗口。点击菜单查看或刷新。")
        if let host = window.contentView {
            let desired = host.fittingSize
            if abs(desired.height - host.frame.height) > 1 && drawer?.canResizeContent != false {
                let top = window.frame.maxY
                window.setContentSize(desired)
                window.setFrameOrigin(NSPoint(x: window.frame.minX, y: top - window.frame.height))
                drawer?.reposition()
            }
        }
    }
    private func evaluateQuotaAlerts() {
        let revision = model.state.revision
        let scope = model.state.scope
        let stamp = model.state.credentialStamp
        let updatedAt = model.updatedAt
        quotaNotifications.evaluate(state: model.state, fresh: model.fresh) { [weak self] in
            guard let self else { return false }
            return self.model.state.revision == revision && self.model.state.scope == scope &&
                self.model.state.credentialStamp == stamp && self.model.updatedAt == updatedAt && self.model.fresh
        }
    }
    @objc func toggleQuotaAlerts() { (window as? DrawerWindow)?.focusForInteraction(); quotaNotifications.toggle() }
    @objc func testQuotaAlert() { quotaNotifications.sendTest() }
    @objc func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
        quotaNotifications.refreshPermission()
    }
    @objc func showWindow() { drawer.reveal(grace: 3, focus: true) }
    @objc func toggleAutoHide() {
        drawer.setEnabled(!drawer.enabled)
    }
    @objc func togglePinned() { (window as? DrawerWindow)?.focusForInteraction(); drawer.setPinned(!drawer.pinned) }
    @objc func collapseToEdge() { if !drawer.enabled { drawer.setEnabled(true) }; drawer.collapse(manual: true) }
    @objc func moveToScreen() { if !drawer.enabled { drawer.setEnabled(true) }; drawer.selectScreenUnderMouse(); drawer.reveal(grace: 3) }
    @objc func dockTop() { drawer.dock(to: .top) }
    @objc func dockLeft() { drawer.dock(to: .left) }
    @objc func dockRight() { drawer.dock(to: .right) }
    @objc func refresh() { (window as? DrawerWindow)?.focusForInteraction(); model.refresh() }
    @objc func quit() { NSApp.terminate(nil) }
}

if CommandLine.arguments.contains("--check") {
    let client = CodexConnection()
    do {
        let before = try client.readCurrentAccount()
        guard let owner = before.selectionKey else { throw WidgetError.message(L("当前没有可验证的 Codex ChatGPT 登录账户。")) }
        let s = try client.read()
        let after = try client.readCurrentAccount()
        guard after.selectionKey == owner else { throw WidgetError.message(L("查询期间账户发生变化，请重试。")) }
        print("LIVE CHECK OK | accountVerified=true | resetScopeVerified=\(after.ownerKey != nil && s.accountId != nil) | buckets=\(s.buckets.count) | resetCredits=\(s.resetCount) | primaryRemaining=\(s.rateLimits.primary?.remaining ?? -1)% | secondaryRemaining=\(s.rateLimits.secondary?.remaining ?? -1)%")
        client.stop()
    } catch { fputs("CHECK FAILED: \(error.localizedDescription)\n", stderr); exit(1) }
} else if CommandLine.arguments.contains("--self-test") {
    let minimal = #"{"rateLimits":{"primary":{"usedPercent":25,"windowDurationMins":300,"resetsAt":2000000000},"secondary":null},"rateLimitResetCredits":{"availableCount":1,"credits":null}}"#
    let accountA = try JSONDecoder().decode(CodexAccountResponse.self, from: Data(#"{"account":{"type":"chatgpt","email":"alpha@example.test","planType":"team","workspaceName":"Shared"},"userId":"user-a"}"#.utf8))
    let accountB = try JSONDecoder().decode(CodexAccountResponse.self, from: Data(#"{"account":{"type":"chatgpt","email":"beta@example.test","planType":"team","workspaceName":"Shared"},"userId":"user-b"}"#.utf8))
    let sharedQuota = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(#"{"rateLimits":{},"accountId":"same-team-workspace","rateLimitResetCredits":{"availableCount":1}}"#.utf8))
    let exhaustedQuota = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(#"{"ordinaryUsageAllowed":false,"rateLimits":{"primary":{"usedPercent":100,"windowDurationMins":300},"planType":"team"},"accountId":"same-team-workspace","rateLimitResetCredits":{"availableCount":1}}"#.utf8))
    let missingMetadata = try JSONDecoder().decode(CodexAccountResponse.self, from: Data(#"{"account":null,"userId":null}"#.utf8))
    let activeSessions = try JSONDecoder().decode(CodexSessions.self, from: Data(#"{"activeSessionId":"active-a","sessions":[{"sessionId":"active-a","userId":"user-a","email":"alpha@example.test","isActive":true,"selectedWorkspaceAccountId":"same-team-workspace","workspaces":[{"accountId":"same-team-workspace","name":"Shared"}]}]}"#.utf8))
    let noSessions = try JSONDecoder().decode(CodexSessions.self, from: Data(#"{"activeSessionId":null,"sessions":[]}"#.utf8))
    let recovered = CodexAccountResolver.resolve(metadata: missingMetadata, sessions: activeSessions, quota: exhaustedQuota)!
    precondition(recovered.ownerKey == accountA.ownerKey)
    var movedWorkspace = recovered
    movedWorkspace.selectedWorkspaceAccountId = "different-workspace-same-name"
    precondition(movedWorkspace.selectionKey != recovered.selectionKey)
    precondition(!CodexAccountResolver.confirmsLogout(metadata: missingMetadata, sessions: noSessions, quota: exhaustedQuota, authKnownAbsent: true))
    precondition(!CodexAccountResolver.confirmsLogout(metadata: missingMetadata, sessions: noSessions, quota: nil))
    precondition(CodexAccountResolver.confirmsLogout(metadata: missingMetadata, sessions: noSessions, quota: nil, authKnownAbsent: true))
    var exhaustedState = AccountState()
    exhaustedState.acceptAccount(recovered, revision: exhaustedState.revision)
    exhaustedState.acceptQuota(exhaustedQuota, accountKey: recovered.selectionKey!, stamp: "auth-a", revision: exhaustedState.revision)
    precondition(exhaustedState.status == .signedIn && exhaustedState.snapshot?.rateLimits.primary?.remaining == 0)
    precondition(exhaustedState.canOfferReset(stamp: "auth-a", recentlyRead: true))
    precondition(exhaustedState.preserveVerifiedAccount(afterFailure: recovered, stamp: "auth-a", currentStamp: "auth-a"))
    precondition(exhaustedState.canOfferReset(stamp: "auth-a", recentlyRead: true))
    precondition(!exhaustedState.preserveVerifiedAccount(afterFailure: accountB, stamp: "auth-a", currentStamp: "auth-a"))
    precondition(!exhaustedState.canOfferReset(stamp: "different-login", recentlyRead: true))
    let otherWorkspace = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(#"{"rateLimits":{},"accountId":"other-workspace"}"#.utf8))
    precondition(CodexAccountResolver.resolve(metadata: missingMetadata, sessions: activeSessions, quota: otherWorkspace) == nil)
    var unknownIdentity = AccountState()
    unknownIdentity.acceptUnverifiedQuota(exhaustedQuota, stamp: "auth-a", revision: unknownIdentity.revision)
    precondition(unknownIdentity.status == .unavailable && unknownIdentity.snapshot?.resetCount == 1)
    precondition(!unknownIdentity.canOfferReset(stamp: "auth-a", recentlyRead: true))
    var accounts = AccountState()
    let oldRevision = accounts.revision
    precondition(accounts.acceptAccount(accountA, revision: oldRevision))
    precondition(accounts.acceptQuota(sharedQuota, accountKey: accountA.selectionKey!, stamp: "auth-a", revision: oldRevision))
    let intentA = ResetIntent(scope: accounts.scope!, revision: oldRevision, credentialStamp: "auth-a", availableCount: 1, accountLabel: "A")
    precondition(intentA.matches(accounts, currentStamp: "auth-a"))
    precondition(accounts.acceptAccount(accountB, revision: oldRevision) && accounts.snapshot == nil && accounts.scope == nil)
    precondition(!accounts.acceptQuota(sharedQuota, accountKey: accountA.selectionKey!, stamp: "auth-a", revision: oldRevision))
    precondition(accounts.acceptQuota(sharedQuota, accountKey: accountB.selectionKey!, stamp: "auth-b", revision: oldRevision))
    precondition(!intentA.matches(accounts, currentStamp: "auth-b"))
    precondition(intentA.scope.storageKey != accounts.scope!.storageKey)
    accounts.invalidate()
    precondition(accounts.account == nil && accounts.snapshot == nil && accounts.scope == nil)
    precondition(!accounts.acceptAccount(accountA, revision: oldRevision))
    precondition(!accounts.acceptQuota(sharedQuota, accountKey: accountA.selectionKey!, stamp: "auth-a", revision: oldRevision))
    precondition(accounts.acceptAccount(accountA, revision: accounts.revision))
    precondition(accounts.acceptQuota(sharedQuota, accountKey: accountA.selectionKey!, stamp: "auth-a", revision: accounts.revision))
    precondition(!intentA.matches(accounts, currentStamp: "auth-a"))
    let loggedOut = try JSONDecoder().decode(CodexAccountResponse.self, from: Data(#"{"account":null,"userId":null}"#.utf8))
    precondition(loggedOut.selectionKey == nil)
    let s = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(minimal.utf8))
    precondition(s.rateLimits.primary?.remaining == 75 && s.resetCount == 1 && s.buckets.count == 1)
    precondition(s.ordinaryUsageAllowed == nil)
    let unknown = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(#"{"rateLimits":{}}"#.utf8))
    precondition(unknown.resetCount == 0 && unknown.rateLimits.primary == nil)
    let over = try JSONDecoder().decode(QuotaWindow.self, from: Data(#"{"usedPercent":150}"#.utf8))
    precondition(over.remaining == 0)
    precondition(countdown(10, now: Date(timeIntervalSince1970: 20)) == L("等待服务端更新"))
    precondition(countdown(nil, now: Date()) == L("重置时间未提供"))
    for screen in [NSRect(x: 0, y: 0, width: 1440, height: 900), NSRect(x: -1920, y: 200, width: 1920, height: 1080)] {
        let frames = DrawerGeometry.frames(in: screen, windowSize: NSSize(width: 384, height: 510))
        precondition(frames.trigger.maxX == screen.maxX && frames.trigger.width == 12)
        precondition(frames.drawer.maxX == frames.trigger.minX && frames.drawer.midY == screen.midY)
        precondition(screen.contains(frames.drawer) && screen.contains(frames.trigger))
        let dragged = frames.drawer.offsetBy(dx: -160, dy: 80)
        let anchor = NSPoint(x: dragged.maxX + 6, y: dragged.midY)
        let restored = DrawerGeometry.frames(in: screen, windowSize: dragged.size, anchor: anchor)
        precondition(restored.drawer == dragged)
        precondition(restored.trigger.origin == frames.trigger.origin.applying(CGAffineTransform(translationX: -160, y: 80)))
        let left = DrawerGeometry.frames(in: screen, windowSize: dragged.size, anchor: NSPoint(x: screen.minX + 6, y: screen.midY), edge: .left)
        precondition(left.trigger.minX == screen.minX && left.drawer.minX == left.trigger.maxX)
        let clamped = DrawerGeometry.frames(in: screen, windowSize: dragged.size, anchor: NSPoint(x: screen.maxX + 1000, y: screen.maxY + 1000))
        precondition(screen.contains(clamped.drawer) && screen.contains(clamped.trigger))
        for edge in DockEdge.allCases {
            let layout = DrawerGeometry.frames(in: screen, windowSize: dragged.size, edge: edge)
            precondition(screen.contains(layout.drawer) && screen.contains(layout.trigger))
            if edge == .top {
                precondition(layout.trigger.height == 12 && layout.trigger.width == 120)
                precondition(layout.trigger.maxY == screen.maxY && layout.drawer.maxY == layout.trigger.minY)
            }
            for step in 0...60 {
                let free = layout.drawer.offsetBy(dx: CGFloat(step * 3 - 100), dy: CGFloat(step * 2 - 50))
                let grip = DrawerGeometry.handle(for: free, edge: edge)
                precondition(DrawerGeometry.drawer(for: grip, size: free.size, edge: edge) == free)
            }
        }
        let nearTop = NSRect(x: screen.midX - 192, y: screen.maxY - 510, width: 384, height: 510)
        precondition(DrawerGeometry.dropEdge(frame: nearTop, in: screen, current: .right) == .top)
        let corner = NSRect(x: screen.maxX - 384, y: screen.maxY - 510, width: 384, height: 510)
        precondition(DrawerGeometry.dropEdge(frame: corner, in: screen, current: .right) == .right)
    }
    let small = DrawerGeometry.frames(in: NSRect(x: 0, y: 0, width: 320, height: 480), windowSize: NSSize(width: 384, height: 600))
    precondition(small.drawer.minX == 0 && small.drawer.height == 480)
    precondition(DragCoordinates.screenPoint(quartz: NSPoint(x: -120, y: 30), primaryTop: 900) == NSPoint(x: -120, y: 870))
    var desktop = WindowBehavior(autoHide: true, pinned: false, docked: false)
    precondition(!desktop.automaticallyHides && !desktop.floatsAboveApps && desktop.autoHide)
    desktop.pinned = true
    precondition(!desktop.automaticallyHides && desktop.floatsAboveApps)
    desktop.pinned = false
    desktop.docked = true
    precondition(desktop.automaticallyHides && desktop.autoHide)
    let desktopBounds = NSRect(x: 0, y: 0, width: 1440, height: 900)
    let desktopWindow = NSRect(x: 300, y: 180, width: 384, height: 514)
    precondition(DrawerGeometry.floatingFrame(desktopWindow, in: desktopBounds) == desktopWindow)
    let flushLeft = NSRect(x: 0, y: 0, width: 384, height: 514)
    precondition(DrawerGeometry.floatingFrame(flushLeft, in: desktopBounds) == flushLeft)
    for autoHide in [false, true] {
        for pinned in [false, true] {
            var behavior = WindowBehavior(autoHide: autoHide, pinned: pinned)
            precondition(behavior.automaticallyHides == (autoHide && !pinned))
            behavior.pinned.toggle()
            precondition(behavior.autoHide == autoHide)
            precondition(behavior.automaticallyHides == (autoHide && pinned))
            behavior.prepareManualCollapse()
            precondition(!behavior.pinned && behavior.autoHide == autoHide)
        }
    }
    let nativeApplication = NSApplication.shared
    nativeApplication.setActivationPolicy(.prohibited)
    let passivePanel = DrawerWindow(contentRect: NSRect(x: 0, y: 0, width: 384, height: 480), styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: true)
    precondition(passivePanel.styleMask.contains(.nonactivatingPanel))
    precondition(passivePanel.canBecomeKey && passivePanel.canBecomeMain)
    testMenuTracking()
    testQuotaWork()
    testLocalization()
    testLowQuotaAlerts()
    print("SELF TEST OK: nested menu tracking and auto-hide guards; silent polling, coalesced manual refresh, queued scoped reset; Chinese/English localization, language fallback and format safety; low-quota alert thresholds, persistence, recovery, account isolation; exhausted quota retains login/reset, active-session identity fallback, transient errors, A/B account isolation, stale responses, layout and focus; no reset requests sent.")
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
