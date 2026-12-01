import Foundation
import Darwin

func worker(_ command: String) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
    process.arguments = [command]
    let output = Pipe()
    process.standardOutput = output
    // Errors go to daemon's stderr; launchd discards it. State logging stays bounded.
    process.standardError = FileHandle.nullDevice
    try process.run()
    let deadline = Date().addingTimeInterval(25)
    while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
    if process.isRunning {
        process.terminate()
        Thread.sleep(forTimeInterval: 0.2)
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        throw Failure.message("API worker timed out")
    }
    guard process.terminationStatus == 0 else { throw Failure.message("API worker failed; run snapshot manually for details") }
    return output.fileHandleForReading.readDataToEndOfFile()
}
func daemon(_ settings: Settings) {
    var retry = RetryPolicy(interval: settings.poll, maximum: settings.maximum)
    var previous = ""
    func log(_ state: String) {
        guard state != previous else { return }
        previous = state
        // Unified logging persists bounded records without an ever-growing file.
        NSLog("HeadlessSidecar: %@", state)
    }
    while true {
        var delay = settings.poll
        do {
            let displays = try JSONDecoder().decode(DisplayStatus.self, from: worker("_displays"))
            // Avoid even querying Sidecar while a physical monitor supplies the screen.
            let state = displays.physicalExternalDisplay
                ? Snapshot(reachable: [], connected: [])
                : try JSONDecoder().decode(Snapshot.self, from: worker("_snapshot"))
            let target = automaticTargetState(name: settings.name, reachable: state.reachable, connected: state.connected,
                                              externalDisplay: displays.physicalExternalDisplay)
            if target == .paused {
                log("paused: physical external display connected"); retry.reset()
            } else if target == .connected {
                log("connected: \(settings.name)"); retry.reset()
            } else if target == .ready {
                _ = try worker("_connect")
                let after = try JSONDecoder().decode(Snapshot.self, from: worker("_snapshot"))
                guard after.connected.contains(settings.name) else { throw Failure.message("Connection not confirmed") }
                log("connected: \(settings.name)"); retry.reset()
            } else {
                log("target unreachable or ambiguous"); delay = retry.failed()
            }
        } catch {
            log("retrying: \(error)"); delay = retry.failed()
        }
        Thread.sleep(forTimeInterval: delay)
    }
}
do {
    let command = CommandLine.arguments.dropFirst().first ?? "help"
    switch command {
    case "displays":
        print(String(decoding: try worker("_displays"), as: UTF8.self), terminator: "")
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
        // Recheck immediately before a request if a monitor was attached mid-poll.
        if try !displayStatus().physicalExternalDisplay {
            try Sidecar().connect(Settings(values: ProcessInfo.processInfo.environment))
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
    FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1)
}
