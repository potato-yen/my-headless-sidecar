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
    let reason: String?
    if context.physicalExternalDisplay { reason = "physical external display connected" }
    else if context.eligibility != .ready { reason = context.eligibility.rawValue }
    else if context.sidecarDisplayCount > 0 { reason = "Sidecar display already exists" }
    else { reason = nil }
    if let reason = reason {
        throw ConnectionFailure(domain: "HeadlessSidecar.Deferred", code: 1, message: reason)
    }
    try connect()
}

func processStartTime(_ pid: Int32) -> Date? {
    var info = proc_bsdinfo()
    let size = MemoryLayout<proc_bsdinfo>.size
    guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(size)) == Int32(size),
          info.pbi_start_tvsec > 0 else { return nil }
    return Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1_000_000)
}

struct RuntimeStatus: Codable {
    let processID: Int32
    let processStartedAt: Date?
    let updatedAt: Date
    let maximumAge: TimeInterval
    let status: AutomationStatus
    static var location: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
            .appendingPathComponent("Library/Application Support/HeadlessSidecar/state.json")
    }
    func isCurrent(processID: Int32, processStartedAt: Date?, now: Date) -> Bool {
        guard let birth = processStartedAt, self.processStartedAt == birth else { return false }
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
