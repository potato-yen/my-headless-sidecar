import Foundation
import Darwin
import os

private let serviceLogger = Logger(subsystem: "local.headless-sidecar", category: "automation")
private func logService(_ message: String, privateDetail: String? = nil) {
    // Public state/error codes remain filterable; framework text may contain user data.
    if let detail = privateDetail {
        serviceLogger.notice("HeadlessSidecar: \(message, privacy: .public); details: \(detail, privacy: .private)")
    } else {
        serviceLogger.notice("HeadlessSidecar: \(message, privacy: .public)")
    }
}
private func logServiceState(_ status: AutomationStatus) {
    let reason: String
    let detail: String?
    switch status.state {
    case "backoff": reason = "waiting before next attempt"; detail = status.reason
    case "paused-failures": reason = "automatic attempts stopped"; detail = status.reason
    case "observation-error": reason = "cannot observe connection state"; detail = status.reason
    default: reason = status.reason; detail = nil
    }
    let error = status.lastFailure.map { "; last error: \($0.domain) (\($0.code))" } ?? ""
    logService("\(status.state): \(reason) [attempts \(status.attempts)/3]\(error)", privateDetail: detail)
}

func worker(_ command: String) throws -> Data {
    try runWorker(executable: URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL, arguments: [command])
}
func daemon(_ settings: Settings) {
    var controller = ReconnectController(settings: settings)
    let monitor = SessionMonitor()
    let processBirth = processStartTime(getpid())
    var previous = ""
    var lastWrite = Date.distantPast
    var writeFailed = false
    func context(acknowledgeInterruption: Bool) throws -> ConnectionContext {
        let value = try JSONDecoder().decode(ConnectionContext.self, from: worker("_context"))
        return monitor.observe(value, acknowledgeInterruption: acknowledgeInterruption)
    }
    while true {
        let status = controller.tick(context: { try context(acknowledgeInterruption: true) }, snapshot: {
            try JSONDecoder().decode(Snapshot.self, from: worker("_snapshot"))
        }, connect: {
            // Parent notifications and worker observations both guard this boundary.
            try guardedConnect(context: { try context(acknowledgeInterruption: false) }) { _ = try worker("_connect") }
        }, clock: { ProcessInfo.processInfo.systemUptime })
        let message = "\(status.state): \(status.reason) [attempts \(status.attempts)/3]"
        let changed = message != previous
        if changed { logServiceState(status); previous = message }
        if changed || Date().timeIntervalSince(lastWrite) >= 30 {
            do {
                try RuntimeStatus(processID: getpid(), processStartedAt: processBirth, updatedAt: Date(), maximumAge: max(120, settings.poll * 2 + 60),
                                  status: status).save(to: RuntimeStatus.location)
                lastWrite = Date()
                if writeFailed { logService("runtime status writes restored") }
                writeFailed = false
            } catch {
                if !writeFailed {
                    let failure = ConnectionFailure(error)
                    logService("cannot save runtime status: \(failure.domain) (\(failure.code))", privateDetail: failure.message)
                }
                writeFailed = true
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(status.nextDelay))
    }
}
do {
    let command = CommandLine.arguments.dropFirst().first ?? "help"
    switch command {
    case "displays":
        print(String(decoding: try worker("_displays"), as: UTF8.self), terminator: "")
    case "automation-status":
        let pid = CommandLine.arguments.count == 3 ? Int32(CommandLine.arguments[2]) ?? 0 : 0
        if let record = try? RuntimeStatus.read(from: RuntimeStatus.location), record.isCurrent(processID: pid, processStartedAt: processStartTime(pid), now: Date()) {
            print("Automation: \(record.status.state) — \(record.status.reason)")
            print("Attempts: \(record.status.attempts)/3")
            if let failure = record.status.lastFailure { print("Last error: \(failure)") }
        } else {
            print("Automation: unavailable (no current status for this service process)")
        }
    case "_context":
        let data = try JSONEncoder().encode(displayStatus().context)
        print(String(decoding: data, as: UTF8.self))
    case "_displays":
        let data = try JSONEncoder().encode(displayStatus())
        print(String(decoding: data, as: UTF8.self))
    case "snapshot":
        print(String(decoding: try worker("_snapshot"), as: UTF8.self), terminator: "")
    case "_snapshot":
        let data = try JSONEncoder().encode(Sidecar().snapshot())
        print(String(decoding: data, as: UTF8.self))
    case "connect": _ = try worker("_connect")
    case "_connect":
        try guardedConnect(context: { try displayStatus().context }) {
            try Sidecar().connect(Settings(values: ProcessInfo.processInfo.environment), beforeRequest: {
                try guardedConnect(context: { try displayStatus().context }, connect: {})
            })
        }
    case "agent-plist":
        guard CommandLine.arguments.count == 4 else { throw Failure.message("agent-plist requires runner and destination") }
        try writeLaunchAgent(runner: CommandLine.arguments[2], destination: CommandLine.arguments[3])
    case "setup":
        guard CommandLine.arguments.count == 3 else { throw Failure.message("setup requires config path") }
        let saved = try interactiveSetup(config: URL(fileURLWithPath: CommandLine.arguments[2]),
                                         environment: ProcessInfo.processInfo.environment, discover: {
            try JSONDecoder().decode(Snapshot.self, from: worker("_snapshot")).reachable
        })
        if !saved { print("已取消，設定未變更。背景服務未重新啟動。"); exit(2) }
    case "validate": _ = try Settings(values: ProcessInfo.processInfo.environment)
    case "daemon": daemon(try Settings(values: ProcessInfo.processInfo.environment))
    default: print("Usage: headless-sidecar snapshot|displays|connect|daemon|setup <config-path>"); exit(1)
    }
} catch {
    if CommandLine.arguments.dropFirst().first?.hasPrefix("_") == true,
       let data = try? JSONEncoder().encode(ConnectionFailure(error)) {
        FileHandle.standardOutput.write(data)
    } else {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
    }
    exit(1)
}
