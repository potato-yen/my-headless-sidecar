import Foundation
func check(_ value: @autoclosure () -> Bool) { precondition(value()) }
let defaults = try Settings(values: ["IPAD_NAME": "Test iPad"])
check(defaults.poll == 5 && defaults.maximum == 60 && defaults.mode == .auto)
for values in [["IPAD_NAME":""], ["IPAD_NAME":"x", "POLL_INTERVAL":"0"], ["IPAD_NAME":"x", "CONNECTION_MODE":"bad"], ["IPAD_NAME":"x", "BACKOFF_MAX":"NaN"]] {
    do { _ = try Settings(values: values); fatalError("accepted invalid configuration") } catch {}
}
var retry = RetryPolicy(interval: 5, maximum: 60)
check(retry.failed() == 5)
check(retry.failed() == 10)
for _ in 0..<100 { _ = retry.failed() }
check(retry.failed() == 60)
retry.reset()
check(retry.failed() == 5)
let capped = try Settings(values: ["IPAD_NAME":"x", "POLL_INTERVAL":"100", "BACKOFF_MAX":"20"])
check(capped.maximum == 20)
check(targetState(name: "x", reachable: ["x"], connected: ["x"]) == .connected)
check(targetState(name: "x", reachable: [], connected: ["x"]) == .connected)
check(targetState(name: "x", reachable: ["x", "x"], connected: []) == .unavailable)
check(targetState(name: "x", reachable: ["other"], connected: []) == .unavailable)
check(targetState(name: "x", reachable: ["x"], connected: []) == .ready)
let monitor = DisplayIdentity(vendor: 13929, product: 16549)
let tablet = DisplayIdentity(vendor: 1552, product: 999)
check(hasPhysicalExternalDisplay(online: [OnlineDisplay(identity: monitor, builtin: false)], hardware: [monitor]))
check(!hasPhysicalExternalDisplay(online: [OnlineDisplay(identity: monitor, builtin: true)], hardware: [monitor]))
check(!hasPhysicalExternalDisplay(online: [OnlineDisplay(identity: tablet, builtin: false)], hardware: [monitor]))
check(!hasPhysicalExternalDisplay(online: [], hardware: [monitor]))
check(automaticTargetState(name: "x", reachable: ["x"], connected: [], externalDisplay: true) == .paused)
check(automaticTargetState(name: "x", reachable: ["x"], connected: ["x"], externalDisplay: true) == .paused)
check(automaticTargetState(name: "x", reachable: ["x"], connected: [], externalDisplay: false) == .ready)
check(automaticTargetState(name: "x", reachable: ["x"], connected: ["x"], externalDisplay: false) == .connected)
print("All policy tests passed")
