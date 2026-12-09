import Foundation
import Darwin

func runWorker(executable: URL, arguments: [String], timeout: TimeInterval = 25) throws -> Data {
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    let deadline = ProcessInfo.processInfo.systemUptime + timeout
    while process.isRunning && ProcessInfo.processInfo.systemUptime < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    if process.isRunning {
        process.terminate()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        throw ConnectionFailure(domain: "HeadlessSidecar.Worker", code: 2, message: "API worker timed out")
    }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    guard process.terminationStatus == 0 else {
        if let failure = try? JSONDecoder().decode(ConnectionFailure.self, from: data) { throw failure }
        throw ConnectionFailure(domain: "HeadlessSidecar.Worker", code: Int(process.terminationStatus),
                                message: "API worker failed without structured error details")
    }
    return data
}

// The connect worker repeats these checks after the daemon's observation.
func guardedConnect(context: () throws -> ConnectionContext, connect: () throws -> Void) throws {
    let context = try context()
    guard !context.physicalExternalDisplay, context.eligibility == .ready, context.sidecarDisplayCount == 0 else {
        throw ConnectionFailure(domain: "HeadlessSidecar.Deferred", code: 1,
                                message: "connection conditions changed; request skipped")
    }
    try connect()
}

struct RuntimeStatus: Codable {
    let processID: Int32
    let updatedAt: Date
    let maximumAge: TimeInterval
    let status: AutomationStatus
    static var location: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
            .appendingPathComponent("Library/Application Support/HeadlessSidecar/state.json")
    }
    func isCurrent(processID: Int32, now: Date) -> Bool {
        let age = now.timeIntervalSince(updatedAt)
        return processID > 0 && self.processID == processID && age >= -5 && age <= maximumAge
    }
    func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    static func read(from url: URL) throws -> RuntimeStatus {
        try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
