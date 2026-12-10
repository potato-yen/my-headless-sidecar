import Foundation

struct Snapshot: Codable {
    let reachable: [String]
    let connected: [String]
}

struct ConnectionFailure: Error, Codable, Equatable, CustomStringConvertible {
    let domain: String
    let code: Int
    let message: String
    init(domain: String, code: Int, message: String) {
        self.domain = domain; self.code = code; self.message = message
    }
    init(_ error: Error) {
        if let failure = error as? ConnectionFailure { self = failure; return }
        let error = error as NSError
        self.init(domain: error.domain, code: error.code, message: error.localizedDescription)
    }
    var description: String { "\(domain) (\(code)): \(message)" }
}

enum MacEligibility: String, Codable {
    case ready, lidClosed, locked, screenAsleep, sleeping, unavailable
}
struct ConnectionContext: Codable {
    let physicalExternalDisplay: Bool
    let sidecarDisplayCount: Int
    let eligibility: MacEligibility
}
struct AutomationStatus: Codable, Equatable {
    let state: String
    let reason: String
    let attempts: Int
    let lastFailure: ConnectionFailure?
    let nextDelay: Double
}

// Pure controller: OS reads and the connect request are supplied at the boundary.
// Reachability and transient API success never rearm an exhausted request budget.
struct ReconnectController {
    let settings: Settings
    private var retry: RetryPolicy
    private var attempts = 0
    private var halted = false
    private var lastFailure: ConnectionFailure?
    private var eligibleSince: Double?
    private var rearmPending = true
    private var connectedSince: Double?
    private var nextAttempt: Double = 0

    init(settings: Settings) {
        self.settings = settings
        retry = RetryPolicy(interval: settings.poll, maximum: settings.maximum)
    }
    private func status(_ state: String, _ reason: String, delay: Double? = nil) -> AutomationStatus {
        AutomationStatus(state: state, reason: reason, attempts: attempts,
                         lastFailure: lastFailure, nextDelay: delay ?? settings.poll)
    }
    mutating func tick(context: () throws -> ConnectionContext, snapshot: () throws -> Snapshot,
                       connect: () throws -> Void, clock: () -> Double) -> AutomationStatus {
        var contextReadable = false
        do {
            let context = try context()
            contextReadable = true
            var now = clock()
            if context.physicalExternalDisplay || context.eligibility != .ready {
                eligibleSince = nil; connectedSince = nil
                // An unknown observation must not manufacture a new user session.
                if context.physicalExternalDisplay || context.eligibility != .unavailable { rearmPending = true }
                return status("paused", context.physicalExternalDisplay ? "physical external display connected" : context.eligibility.rawValue)
            }
            if eligibleSince == nil { eligibleSince = now }
            if now - eligibleSince! < 5 { return status("settling", "waiting for Mac session to settle") }
            if rearmPending {
                rearmPending = false; attempts = 0; halted = false
                lastFailure = nil; retry.reset(); nextAttempt = 0
            }
            let state = try snapshot()
            now = clock()
            if state.connected.contains(settings.name) {
                guard context.sidecarDisplayCount > 0 else {
                    connectedSince = nil
                    return status("session-retained", "API reports connected but no online Sidecar display; video is unverified")
                }
                if connectedSince == nil { connectedSince = now }
                if now - connectedSince! >= 30 {
                    attempts = 0; halted = false; lastFailure = nil; retry.reset(); nextAttempt = 0
                }
                return status("connected", "Sidecar API and online display observed; video is unverified")
            }
            connectedSince = nil
            guard context.sidecarDisplayCount == 0 else {
                return status("session-inconsistent", "Sidecar display already exists without the target API session; new requests paused")
            }
            guard !halted && attempts < 3 else {
                return status("paused-failures", "automatic attempts stopped; wake/unlock the Mac or run sidecar restart to retry")
            }
            guard targetState(name: settings.name, reachable: state.reachable, connected: state.connected) == .ready else {
                return status("unavailable", "target unreachable or ambiguous")
            }
            guard now >= nextAttempt else {
                return status("backoff", "waiting before next attempt", delay: min(settings.poll, nextAttempt - now))
            }
            // Reserve budget before the call, including callbacks which never attach a display.
            attempts += 1
            do {
                try connect()
                nextAttempt = clock() + retry.failed()
                return status("confirming", "request completed; waiting for API and online display confirmation")
            } catch {
                let failure = ConnectionFailure(error)
                if failure.domain == "HeadlessSidecar.Deferred" {
                    attempts -= 1
                    eligibleSince = nil; connectedSince = nil
                    return status("deferred", failure.message)
                }
                lastFailure = failure
                halted = failure.domain == "SidecarErrorDomain" && failure.code == -501
                nextAttempt = clock() + retry.failed()
                return status(halted || attempts >= 3 ? "paused-failures" : "backoff", failure.description)
            }
        } catch {
            connectedSince = nil
            if !contextReadable { eligibleSince = nil }
            let observationFailure = ConnectionFailure(error)
            if lastFailure == nil { lastFailure = observationFailure }
            return status("observation-error", "cannot observe connection state: \(observationFailure)")
        }
    }
}
