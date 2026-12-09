import Foundation

func check(_ value: @autoclosure () -> Bool, _ message: String) {
    guard value() else { fatalError(message) }
}
let ready = ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .ready)
let device = Snapshot(reachable: ["iPad"], connected: [])
let settings = try Settings(values: ["IPAD_NAME": "iPad"])
func controller() -> ReconnectController { ReconnectController(settings: settings) }
var requests = 0
let failure = ConnectionFailure(domain: "SidecarErrorDomain", code: -201, message: "device timed out")
func fail() throws { requests += 1; throw failure }
var c = controller()
func tick(_ time: Double, context: ConnectionContext = ready, snapshot: Snapshot = device) -> AutomationStatus {
    c.tick(context: { context }, snapshot: { snapshot }, connect: fail, now: time)
}
check(tick(0).state == "settling", "startup must settle before requesting")
_ = tick(5); _ = tick(10); _ = tick(20)
check(requests == 3, "three attempts must be allowed")
check(tick(100).state == "paused-failures", "fourth attempt must pause")
for time in 101...200 {
    _ = tick(Double(time), snapshot: Snapshot(reachable: time % 2 == 0 ? [] : ["iPad"], connected: []))
}
check(requests == 3, "reachability fluctuations must not rearm attempts")
_ = tick(201, context: ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .unavailable))
_ = tick(202); _ = tick(207)
check(requests == 3, "failed eligibility reads must not rearm attempts")
_ = tick(208, context: ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .locked))
check(tick(209).state == "settling", "unlock should settle")
_ = tick(214)
check(requests == 4, "unlock should allow a new bounded round")

c = controller(); requests = 0
_ = tick(0)
let s = c.tick(context: { ready }, snapshot: { device }, connect: {
    requests += 1
    throw ConnectionFailure(domain: "SidecarErrorDomain", code: -501, message: "virtual display failed")
}, now: 5)
check(s.state == "paused-failures" && s.lastFailure?.code == -501, "-501 must pause immediately and retain details")
_ = tick(100)
check(requests == 1, "-501 must not be retried automatically")

for eligibility in [MacEligibility.lidClosed, .locked, .screenAsleep, .sleeping, .unavailable] {
    c = controller(); requests = 0
    for time in [0.0, 5, 100] {
        _ = tick(time, context: ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: eligibility))
    }
    check(requests == 0, "ineligible Mac must not request connections")
}
c = controller(); requests = 0
let monitor = ConnectionContext(physicalExternalDisplay: true, sidecarDisplayCount: 0, eligibility: .ready)
_ = tick(0, context: monitor); _ = tick(100, context: monitor)
_ = tick(101); _ = tick(106)
check(requests == 1, "removing physical monitor should restore eligible attempts")

c = controller(); requests = 0
let display = ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 1, eligibility: .ready)
_ = tick(0); check(tick(5, context: display).state == "session-inconsistent", "existing display must block duplicate request")
check(requests == 0, "existing Sidecar display must not be recreated")
let connected = Snapshot(reachable: ["iPad"], connected: ["iPad"])
check(tick(10, snapshot: connected).state == "session-retained", "API connected without display is not confirmed")
check(requests == 0, "retained API session must not be disturbed")

c = controller(); requests = 0
_ = tick(0); _ = tick(5); _ = tick(10)
check(tick(11, context: display, snapshot: connected).state == "connected", "display and API should confirm attachment")
_ = tick(12) // Short connection does not clear previous failures.
_ = tick(20); _ = tick(100)
check(requests == 3, "brief connected report must not erase attempt budget")
_ = tick(101, context: display, snapshot: connected)
let stable = tick(131, context: display, snapshot: connected)
check(stable.attempts == 0, "stable attachment should reset failures")
_ = tick(132)
check(requests == 4, "real stable session should allow later recovery")

c = controller(); requests = 0
for time in [0.0, 5, 10, 20, 100] {
    _ = c.tick(context: { ready }, snapshot: { device }, connect: { requests += 1 }, now: time)
}
check(requests == 3, "successful callback without attachment must still have a bounded budget")

c = controller(); requests = 0
_ = tick(0)
let unreadable = c.tick(context: { throw failure }, snapshot: { device }, connect: fail, now: 5)
check(requests == 0 && unreadable.lastFailure?.code == -201, "read failure must preserve error without sending a request")
print("All automation tests passed")
