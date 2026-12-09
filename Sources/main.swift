import Foundation
import Darwin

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
        if changed { NSLog("HeadlessSidecar: %@", message); previous = message }
        if changed || Date().timeIntervalSince(lastWrite) >= 30 {
            do {
                try RuntimeStatus(processID: getpid(), processStartedAt: processBirth, updatedAt: Date(), maximumAge: max(120, settings.poll * 2 + 60),
                                  status: status).save(to: RuntimeStatus.location)
                lastWrite = Date()
                if writeFailed { NSLog("HeadlessSidecar: runtime status writes restored") }
                writeFailed = false
            } catch {
                if !writeFailed { NSLog("HeadlessSidecar: cannot save runtime status: %@", String(describing: error)) }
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
