import Foundation
import Darwin
import AppKit

func check(_ value: @autoclosure () -> Bool, _ message: String) {
    guard value() else { fatalError(message) }
}
let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temp) }
let failure = ConnectionFailure(domain: "SidecarErrorDomain", code: -501, message: "virtual display failed")
let payload = try JSONEncoder().encode(failure)
let payloadURL = temp.appendingPathComponent("error.json")
try payload.write(to: payloadURL)
let failScript = temp.appendingPathComponent("fail.sh")
try "cat \"$1\"\nexit 1\n".write(to: failScript, atomically: true, encoding: .utf8)
do {
    _ = try runWorker(executable: URL(fileURLWithPath: "/bin/sh"), arguments: [failScript.path, payloadURL.path])
    fatalError("worker failure accepted")
} catch let error as ConnectionFailure {
    check(error == failure, "worker must preserve private API domain, code and message")
}
let success = try runWorker(executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["ok"])
check(String(decoding: success, as: UTF8.self) == "ok\n", "worker output must remain intact")
do {
    _ = try runWorker(executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "exit 1"])
    fatalError("empty worker failure accepted")
} catch let error as ConnectionFailure {
    check(error.domain == "HeadlessSidecar.Worker", "unstructured worker failures must remain diagnosable")
}
let started = Date()
do {
    _ = try runWorker(executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "trap '' TERM; while :; do :; done"], timeout: 0.15)
    fatalError("worker exceeded timeout")
} catch let error as ConnectionFailure {
    check(error.code == 2 && Date().timeIntervalSince(started) < 3, "unresponsive worker must be killed within bound")
}
let status = AutomationStatus(state: "paused-failures", reason: "attempt limit", attempts: 3, lastFailure: failure, nextDelay: 5)
let now = Date()
let record = RuntimeStatus(processID: 123, processStartedAt: now.addingTimeInterval(-10), updatedAt: now, maximumAge: 120, status: status)
let file = temp.appendingPathComponent("state.json")
try record.save(to: file)
let read = try RuntimeStatus.read(from: file)
check(read.isCurrent(processID: 123, processStartedAt: now.addingTimeInterval(-10), now: now), "current status must be usable")
check(!read.isCurrent(processID: 124, processStartedAt: now.addingTimeInterval(-10), now: now), "another daemon's status must be rejected")
check(!read.isCurrent(processID: 123, processStartedAt: now.addingTimeInterval(-10), now: now.addingTimeInterval(121)), "stale status must be rejected")
check(!read.isCurrent(processID: 123, processStartedAt: now.addingTimeInterval(-10), now: now.addingTimeInterval(-10)), "future status must be rejected")
check(read.status.lastFailure == failure && read.status.attempts == 3, "diagnostics must survive roundtrip")
let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
check((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "status must be private")

var requests = 0
for context in [
    ConnectionContext(physicalExternalDisplay: true, sidecarDisplayCount: 0, eligibility: .ready),
    ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 1, eligibility: .ready),
    ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .locked),
    ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .unavailable)
] {
    do {
        try guardedConnect(context: { context }, connect: { requests += 1 })
        fatalError("unsafe request permitted")
    } catch {}
}
check(requests == 0, "connect worker must recheck context before calling private API")
try guardedConnect(context: {
    ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .ready)
}, connect: { requests += 1 })
check(requests == 1, "eligible connect must reach API")
print("All runtime tests passed")
let unlocked: [String: Any] = ["kCGSSessionOnConsoleKey": true, "kCGSessionLoginDoneKey": true, "kCGSSessionUserIDKey": 123]
check(sessionEligibility(session: unlocked, expectedUID: 123, lidClosed: false, screenAwake: true, isDesktop: false) == .ready, "unlocked console session must allow a logically awake broken panel")
var locked = unlocked; locked["CGSSessionScreenIsLocked"] = true
check(sessionEligibility(session: locked, expectedUID: 123, lidClosed: false, screenAwake: true, isDesktop: false) == .locked, "locked session must block")
check(sessionEligibility(session: unlocked, expectedUID: 124, lidClosed: false, screenAwake: true, isDesktop: false) == .locked, "another user's session must block")
check(sessionEligibility(session: unlocked, expectedUID: 123, lidClosed: nil, screenAwake: true, isDesktop: false) == .unavailable, "unknown laptop lid must block")
check(sessionEligibility(session: unlocked, expectedUID: 123, lidClosed: nil, screenAwake: true, isDesktop: true) == .ready, "desktop without a lid must be supported")
check(sessionEligibility(session: nil, expectedUID: 123, lidClosed: false, screenAwake: true, isDesktop: false) == .unavailable, "missing console dictionary must block")
check(sessionEligibility(session: unlocked, expectedUID: 123, lidClosed: true, screenAwake: true, isDesktop: false) == .lidClosed, "closed lid must block even with awake display")
check(sessionEligibility(session: unlocked, expectedUID: 123, lidClosed: false, screenAwake: false, isDesktop: false) == .screenAsleep, "screen sleep must block")
check(isSidecarDisplay(vendor: 0x6161706c, product: 0x69506164), "Sidecar display must be recognized")
check(!isSidecarDisplay(vendor: 0x6161706c, product: 123), "other Apple virtual displays must not be called Sidecar")
print("All session interpretation tests passed")

check(!read.isCurrent(processID: 123, processStartedAt: now.addingTimeInterval(-5), now: now),
      "fresh record from a reused PID must be rejected")
check(!read.isCurrent(processID: 123, processStartedAt: nil, now: now), "unknown process birth must be rejected")
check(processStartTime(getpid()) != nil, "native process birth query must work for this process")
var malformedLock = unlocked; malformedLock["CGSSessionScreenIsLocked"] = "unknown"
check(sessionEligibility(session: malformedLock, expectedUID: 123, lidClosed: false, screenAwake: true, isDesktop: false) == .unavailable,
      "present malformed lock flag must not mean unlocked")
check(sessionEligibility(session: unlocked, expectedUID: 123, lidClosed: nil, screenAwake: true, isDesktop: false) == .unavailable,
      "missing online builtin panel must not exempt a laptop from lid detection")
check(isKnownDesktopModel("Macmini9,1") && !isKnownDesktopModel("MacBookPro17,1") && !isKnownDesktopModel(nil),
      "only affirmative desktop model evidence may exempt missing lid state")
let explicitFailure = ConnectionFailure(Failure.message("Cannot query online displays"))
check(explicitFailure.message == "Cannot query online displays", "native Failure.message must survive bridging")
let actualErrorScript = temp.appendingPathComponent("native-error.sh")
let actualErrorJSON = temp.appendingPathComponent("native-error.json")
try JSONEncoder().encode(explicitFailure).write(to: actualErrorJSON)
try "cat \"$1\"\nexit 1\n".write(to: actualErrorScript, atomically: true, encoding: .utf8)
do {
    _ = try runWorker(executable: URL(fileURLWithPath: "/bin/sh"), arguments: [actualErrorScript.path, actualErrorJSON.path])
    fatalError("native failure accepted")
} catch let error as ConnectionFailure {
    check(error.message == "Cannot query online displays", "worker must transport actual native failure text")
}
let center = NotificationCenter()
let monitor = SessionMonitor(center: center)
center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
let eligible = ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0, eligibility: .ready)
check(monitor.observe(eligible, acknowledgeInterruption: false).eligibility == .sleeping, "preflight must see brief interruption")
check(monitor.observe(eligible, acknowledgeInterruption: false).eligibility == .sleeping, "preflight must not consume interruption")
check(monitor.observe(eligible, acknowledgeInterruption: true).eligibility == .sleeping, "controller must still observe interruption")
check(monitor.observe(eligible, acknowledgeInterruption: true).eligibility == .ready, "controller may acknowledge interruption once")
print("All process identity, interruption and diagnostic regressions passed")

var interruptedController = ReconnectController(settings: try Settings(values: ["IPAD_NAME": "iPad", "POLL_INTERVAL": "1"]))
var actualRequests = 0
let available = Snapshot(reachable: ["iPad"], connected: [])
func observed() -> ConnectionContext { monitor.observe(eligible, acknowledgeInterruption: true) }
func lateGuardedRequest() throws {
    try guardedConnect(context: { monitor.observe(eligible, acknowledgeInterruption: false) }, connect: { actualRequests += 1 })
}
_ = interruptedController.tick(context: observed, snapshot: { available }, connect: lateGuardedRequest, clock: { 0 })
let raced = interruptedController.tick(context: observed, snapshot: {
    center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
    return available
}, connect: lateGuardedRequest, clock: { 5 })
check(raced.state == "deferred" && raced.attempts == 0 && actualRequests == 0,
      "brief interruption during discovery must defer without spending a request")
let interrupted = interruptedController.tick(context: observed, snapshot: { available }, connect: lateGuardedRequest, clock: { 6 })
check(interrupted.state == "paused", "controller must still acknowledge the preflight interruption")
let resuming = interruptedController.tick(context: observed, snapshot: { available }, connect: lateGuardedRequest, clock: { 7 })
check(resuming.state == "settling" && actualRequests == 0, "resuming after brief interruption must wait five seconds")
_ = interruptedController.tick(context: observed, snapshot: { available }, connect: lateGuardedRequest, clock: { 12 })
check(actualRequests == 1, "full settle after interruption permits one request")
print("All interrupted preflight/controller tests passed")
