import Foundation
import CryptoKit

struct CodexAccount: Decodable, Equatable {
    let type: String
    let email: String?
    let planType: String?
    let workspaceName: String?
}
struct CodexAccountResponse: Decodable, Equatable {
    let account: CodexAccount?
    let userId: String?
    var selectedWorkspaceAccountId: String? = nil
    var ownerKey: String? {
        guard account?.type == "chatgpt" else { return nil }
        if let userId, !userId.isEmpty { return "chatgpt:\(userId)" }
        if let email = account?.email?.lowercased(), !email.isEmpty { return "chatgpt-email:\(email)" }
        return nil
    }
    var selectionKey: String? {
        guard let owner = ownerKey else { return nil }
        let workspace = selectedWorkspaceAccountId ?? account?.workspaceName ?? ""
        let plan = account?.planType ?? ""
        return "\(owner)|workspace:\(workspace)|plan:\(plan)"
    }
    var subtitle: String {
        guard let email = account?.email, let at = email.firstIndex(of: "@") else { return L("当前 Codex 账户") }
        return String(email.prefix(1)) + "***" + email[at...]
    }
}
struct CodexSessionWorkspace: Decodable { let accountId: String; let name: String? }
struct CodexSession: Decodable {
    let sessionId: String
    let email: String?
    let userId: String?
    let isActive: Bool
    let selectedWorkspaceAccountId: String?
    let workspaces: [CodexSessionWorkspace]
}
struct CodexSessions: Decodable {
    let activeSessionId: String?
    let sessions: [CodexSession]
    var active: CodexSession? {
        let matches = sessions.filter { $0.isActive && (activeSessionId == nil || $0.sessionId == activeSessionId) }
        return matches.count == 1 ? matches[0] : nil
    }
    var confirmsNoActiveSession: Bool { activeSessionId == nil && !sessions.contains(where: { $0.isActive }) }
}
enum AccountReadFailure: LocalizedError {
    case signedOut
    case unavailable
    case unverifiedQuota(QuotaSnapshot)
    var errorDescription: String? {
        switch self {
        case .signedOut: return L("Codex 未返回有效登录会话，请在 Codex 中确认登录状态。")
        case .unavailable: return L("账户信息暂时读取失败，正在重试；这不表示额度耗尽或已经退出登录。")
        case .unverifiedQuota: return L("额度已读取，但账户身份暂未确认；正在核对重置所需的用户与工作区。")
        }
    }
}
struct CodexAccountResolver {
    static func resolve(metadata: CodexAccountResponse?, sessions: CodexSessions?, quota: QuotaSnapshot?) -> CodexAccountResponse? {
        if let metadata, metadata.ownerKey != nil { return metadata }
        guard let session = sessions?.active, let quota, let workspace = quota.accountId,
              session.selectedWorkspaceAccountId == workspace else { return nil }
        let account = CodexAccount(type: "chatgpt", email: session.email, planType: quota.rateLimits.planType,
                                   workspaceName: session.workspaces.first(where: { $0.accountId == workspace })?.name)
        let resolved = CodexAccountResponse(account: account, userId: session.userId, selectedWorkspaceAccountId: workspace)
        return resolved.ownerKey == nil ? nil : resolved
    }
    static func confirmsLogout(metadata: CodexAccountResponse?, sessions: CodexSessions?, quota: QuotaSnapshot?, authKnownAbsent: Bool = false) -> Bool {
        authKnownAbsent && metadata != nil && metadata?.account == nil && sessions?.confirmsNoActiveSession == true && quota == nil
    }
}
enum AccountStatus { case checking, signedIn, signedOut, unavailable }
struct AccountScope: Equatable {
    let owner: String
    let workspace: String
    var storageKey: String { SHA256.hash(data: Data((owner + "\u{0}" + workspace).utf8)).map { String(format: "%02x", $0) }.joined() }
}
struct AccountState {
    private(set) var revision = 0
    private(set) var account: CodexAccountResponse?
    private(set) var snapshot: QuotaSnapshot?
    private(set) var credentialStamp: String?
    private(set) var status: AccountStatus = .checking
    var scope: AccountScope? {
        guard let owner = account?.ownerKey, let workspace = snapshot?.accountId, !workspace.isEmpty else { return nil }
        if let selected = account?.selectedWorkspaceAccountId, selected != workspace { return nil }
        return AccountScope(owner: owner, workspace: workspace)
    }
    mutating func invalidate(status: AccountStatus = .checking) {
        revision += 1; account = nil; snapshot = nil; credentialStamp = nil; self.status = status
    }
    @discardableResult mutating func acceptAccount(_ response: CodexAccountResponse, revision: Int) -> Bool {
        guard self.revision == revision else { return false }
        if account?.selectionKey != response.selectionKey { snapshot = nil; credentialStamp = nil }
        account = response
        status = response.ownerKey == nil ? .unavailable : .signedIn
        return true
    }
    @discardableResult mutating func acceptUnverifiedQuota(_ quota: QuotaSnapshot, stamp: String, revision: Int) -> Bool {
        guard self.revision == revision else { return false }
        account = nil; snapshot = quota; credentialStamp = stamp; status = .unavailable
        return true
    }
    @discardableResult mutating func preserveVerifiedAccount(afterFailure verified: CodexAccountResponse?, stamp: String, currentStamp: String) -> Bool {
        guard let verified, verified.selectionKey != nil, verified.selectionKey == account?.selectionKey,
              stamp == currentStamp, credentialStamp == stamp, snapshot != nil else { return false }
        status = .signedIn
        return true
    }
    func canOfferReset(stamp: String, recentlyRead: Bool) -> Bool {
        status == .signedIn && scope != nil && credentialStamp == stamp && recentlyRead && (snapshot?.resetCount ?? 0) > 0
    }
    @discardableResult mutating func acceptQuota(_ quota: QuotaSnapshot, accountKey: String, stamp: String, revision: Int) -> Bool {
        guard self.revision == revision, account?.selectionKey == accountKey else { return false }
        snapshot = quota; credentialStamp = stamp
        return true
    }
}
struct ResetIntent {
    let scope: AccountScope
    let revision: Int
    let credentialStamp: String
    let availableCount: Int
    let accountLabel: String
    func matches(_ state: AccountState, currentStamp: String) -> Bool {
        scope == state.scope && revision == state.revision && credentialStamp == currentStamp
    }
}
struct AuthSourceStamp {
    // Only metadata is inspected. Authentication secrets remain inside Codex.
    static func current() -> String {
        let root = ProcessInfo.processInfo.environment["CODEX_HOME"] ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex").path
        return ["auth.json", "config.toml"].map { name in
            let url = URL(fileURLWithPath: root).appendingPathComponent(name)
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return name + ":missing" }
            let modified = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return name + ":" + String(modified) + ":" + String(describing: attrs[.size]) + ":" + String(describing: attrs[.systemFileNumber])
        }.joined(separator: "|")
    }
}
