import Foundation

// Network serialization is separate from interaction. Background reads keep the
// verified UI usable; explicit actions are coalesced and run after the current read.
enum QuotaActivity { case idle, background, manualRefresh, resetting }
enum NextQuotaWork { case none, manualRefresh, reset(ResetIntent) }
struct QuotaWorkState {
    private(set) var activity: QuotaActivity = .idle
    private var requestedRefresh = false
    private var requestedReset: ResetIntent?
    var busy: Bool { activity != .idle }
    var foreground: Bool { activity == .manualRefresh || activity == .resetting || requestedRefresh || requestedReset != nil }
    var resetting: Bool { activity == .resetting || requestedReset != nil }
    var blocksActions: Bool { foreground }
    @discardableResult mutating func begin(_ activity: QuotaActivity) -> Bool {
        guard !busy, activity != .idle else { return false }
        self.activity = activity
        return true
    }
    mutating func requestRefresh() {
        if activity == .background && requestedReset == nil { requestedRefresh = true }
    }
    @discardableResult mutating func requestReset(_ intent: ResetIntent) -> Bool {
        guard activity == .background, !blocksActions else { return false }
        requestedReset = intent
        return true
    }
    @discardableResult mutating func finish() -> NextQuotaWork {
        let next: NextQuotaWork
        if let intent = requestedReset { next = .reset(intent) }
        else if requestedRefresh { next = .manualRefresh }
        else { next = .none }
        activity = .idle; requestedRefresh = false; requestedReset = nil
        return next
    }
}

func testQuotaWork() {
    var work = QuotaWorkState()
    let intent = ResetIntent(scope: AccountScope(owner: "user-a", workspace: "workspace-a"), revision: 1,
                             credentialStamp: "auth-a", availableCount: 1, accountLabel: "A")
    precondition(!work.busy && !work.blocksActions)
    precondition(work.begin(.background) && work.busy && !work.foreground && !work.blocksActions)
    precondition(!work.begin(.background)) // No overlapping CLI requests.
    if case .none = work.finish() {} else { preconditionFailure() }
    precondition(work.begin(.background))
    work.requestRefresh(); work.requestRefresh()
    precondition(work.foreground && work.blocksActions && !work.resetting)
    if case .manualRefresh = work.finish() {} else { preconditionFailure() }
    precondition(work.begin(.manualRefresh) && work.blocksActions)
    work.requestRefresh() // Repeated clicks do not create a second refresh.
    if case .none = work.finish() {} else { preconditionFailure() }
    precondition(work.begin(.background))
    precondition(work.requestReset(intent) && work.foreground && work.resetting)
    precondition(!work.requestReset(intent)) // One explicit confirmation, one queued reset.
    work.requestRefresh() // A later refresh cannot displace the confirmed reset.
    if case .reset(let queued) = work.finish() {
        precondition(queued.scope == intent.scope && queued.revision == intent.revision && queued.credentialStamp == intent.credentialStamp)
    } else { preconditionFailure() }
    precondition(work.begin(.resetting) && work.busy && work.blocksActions)
    work.requestRefresh()
    if case .none = work.finish() {} else { preconditionFailure() }
    precondition(!work.busy && !work.foreground && !work.resetting)
}
