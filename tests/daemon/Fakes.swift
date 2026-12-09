// Only OS boundaries are replaced. The daemon, controller, workers and status I/O are real.
import Foundation

func fixture(_ name: String) -> URL {
    URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIDECAR_TEST_FIXTURE"]!).appendingPathComponent(name)
}
struct DisplayStatus: Codable {
    let context: ConnectionContext
    var physicalExternalDisplay: Bool { context.physicalExternalDisplay }
}
func displayStatus() throws -> DisplayStatus {
    DisplayStatus(context: try JSONDecoder().decode(ConnectionContext.self, from: Data(contentsOf: fixture("context.json"))))
}
final class SessionMonitor {
    func observe(_ context: ConnectionContext, acknowledgeInterruption: Bool) -> ConnectionContext { context }
}
final class Sidecar {
    init() throws {}
    func snapshot() throws -> Snapshot {
        try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: fixture("snapshot.json")))
    }
    func connect(_ settings: Settings, beforeRequest: () throws -> Void) throws {
        try beforeRequest()
        let handle = try FileHandle(forWritingTo: fixture("requests"))
        defer { try? handle.close() }
        try handle.seekToEnd(); try handle.write(contentsOf: Data("request\n".utf8))
        throw try JSONDecoder().decode(ConnectionFailure.self, from: Data(contentsOf: fixture("failure.json")))
    }
}
