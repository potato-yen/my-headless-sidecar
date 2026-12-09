import Foundation

enum Failure: Error, LocalizedError, CustomStringConvertible {
    case message(String)
    var description: String { switch self { case .message(let text): return text } }
    var errorDescription: String? { description }
}
enum ConnectionMode: String { case wired, wireless, auto }
struct Settings {
    let name: String
    let mode: ConnectionMode
    let poll: Double
    let maximum: Double
    init(values: [String: String]) throws {
        guard let name = values["IPAD_NAME"], !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure.message("IPAD_NAME must be set")
        }
        guard let mode = ConnectionMode(rawValue: values["CONNECTION_MODE"] ?? "auto") else {
            throw Failure.message("CONNECTION_MODE must be wired, wireless or auto")
        }
        func seconds(_ key: String, _ fallback: String) throws -> Double {
            guard let n = Double(values[key] ?? fallback), n.isFinite, n >= 1, n <= 86400 else {
                throw Failure.message("\(key) must be between 1 and 86400 seconds")
            }
            return n
        }
        self.name = name; self.mode = mode
        poll = try seconds("POLL_INTERVAL", "5")
        maximum = try seconds("BACKOFF_MAX", "60")
    }
}
struct RetryPolicy {
    let interval: Double
    let maximum: Double
    private var delay: Double = 0
    init(interval: Double, maximum: Double) { self.interval = interval; self.maximum = maximum }
    mutating func failed() -> Double {
        delay = delay == 0 ? min(interval, maximum) : min(delay * 2, maximum)
        return delay
    }
    mutating func reset() { delay = 0 }
}
enum TargetState { case connected, ready, unavailable, paused }
func targetState(name: String, reachable: [String], connected: [String]) -> TargetState {
    if connected.contains(name) { return .connected }
    return reachable.filter { $0 == name }.count == 1 ? .ready : .unavailable
}
struct DisplayIdentity: Hashable { let vendor: UInt32; let product: UInt32 }
struct OnlineDisplay { let identity: DisplayIdentity; let builtin: Bool }
func hasPhysicalExternalDisplay(online: [OnlineDisplay], hardware: Set<DisplayIdentity>) -> Bool {
    online.contains { !$0.builtin && hardware.contains($0.identity) }
}
func automaticTargetState(name: String, reachable: [String], connected: [String], externalDisplay: Bool) -> TargetState {
    externalDisplay ? .paused : targetState(name: name, reachable: reachable, connected: connected)
}
