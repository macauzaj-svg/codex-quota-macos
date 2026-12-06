import Foundation

// Offline regression coverage; does not request permission or send notifications.
func testLowQuotaAlerts() {
    let now = Date(timeIntervalSince1970: 2000000000)
    let deadline = now.timeIntervalSince1970 + 18000
    let scopeA = AccountScope(owner: "user-a", workspace: "workspace-a")
    let scopeB = AccountScope(owner: "user-b", workspace: "workspace-a")
    let scopeC = AccountScope(owner: "user-a", workspace: "workspace-b")
    func snapshot(_ remaining: Double, reset: Double? = nil, secondary: Double? = nil) -> QuotaSnapshot {
        let primary: [String: Any] = ["usedPercent": 100 - remaining, "windowDurationMins": 300, "resetsAt": reset ?? deadline]
        var bucket: [String: Any] = ["primary": primary]
        if let secondary { bucket["secondary"] = ["usedPercent": 100 - secondary, "windowDurationMins": 10080, "resetsAt": deadline + 86400] }
        let object: [String: Any] = ["rateLimits": bucket, "accountId": "workspace-a"]
        return try! JSONDecoder().decode(QuotaSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
    }
    var ledger = QuotaAlertLedger()
    precondition(ledger.evaluate(scope: scopeA, snapshot: snapshot(21), now: now).isEmpty)
    precondition(ledger.evaluate(scope: scopeA, snapshot: snapshot(20), now: now).map(\.threshold) == [20])
    precondition(ledger.evaluate(scope: scopeA, snapshot: snapshot(19), now: now).isEmpty)
    precondition(ledger.evaluate(scope: scopeA, snapshot: snapshot(10), now: now).map(\.threshold) == [10])
    precondition(ledger.evaluate(scope: scopeA, snapshot: snapshot(0), now: now).isEmpty)
    var restored = try! JSONDecoder().decode(QuotaAlertLedger.self, from: JSONEncoder().encode(ledger))
    precondition(restored.evaluate(scope: scopeA, snapshot: snapshot(0), now: now).isEmpty)
    precondition(restored.evaluate(scope: scopeB, snapshot: snapshot(8), now: now).map(\.threshold) == [10])
    precondition(restored.evaluate(scope: scopeB, snapshot: snapshot(7), now: now).isEmpty)
    precondition(restored.evaluate(scope: scopeC, snapshot: snapshot(0), now: now).map(\.threshold) == [10])
    precondition(restored.evaluate(scope: scopeA, snapshot: snapshot(0), now: now).isEmpty)
    // Reset timestamp jitter does not spam; next cycle does rearm.
    precondition(restored.evaluate(scope: scopeA, snapshot: snapshot(8, reset: deadline + 1), now: now).isEmpty)
    precondition(restored.evaluate(scope: scopeA, snapshot: snapshot(8, reset: deadline + 18000), now: now).map(\.threshold) == [10])
    precondition(restored.evaluate(scope: scopeA, snapshot: snapshot(90, reset: deadline + 18000), now: now).isEmpty)
    precondition(restored.evaluate(scope: scopeA, snapshot: snapshot(19, reset: deadline + 18000), now: now).map(\.threshold) == [20])
    var dual = QuotaAlertLedger()
    precondition(dual.evaluate(scope: scopeA, snapshot: snapshot(18, secondary: 8), now: now).map(\.threshold) == [20, 10])
    precondition(dual.evaluate(scope: scopeA, snapshot: snapshot(17, secondary: 7), now: now).isEmpty)
    precondition(dual.evaluate(scope: scopeA, snapshot: snapshot(8, reset: now.timeIntervalSince1970 - 1, secondary: 7), now: now).isEmpty)
    var fresh = QuotaAlertLedger()
    precondition(fresh.evaluate(scope: scopeA, snapshot: snapshot(0), now: now).count == 1)
    precondition(fresh.evaluate(scope: scopeA, snapshot: snapshot(0), now: now).isEmpty)
}
