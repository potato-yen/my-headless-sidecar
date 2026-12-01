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
            let state = try JSONDecoder().decode(Snapshot.self, from: worker("snapshot"))
            if state.connected.contains(settings.name) {
                log("connected: \(settings.name)"); retry.reset()
            } else if state.reachable.filter({ $0 == settings.name }).count == 1 {
                _ = try worker("connect")
                let after = try JSONDecoder().decode(Snapshot.self, from: worker("snapshot"))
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
    case "snapshot":
        let data = try JSONEncoder().encode(Sidecar().snapshot())
        print(String(decoding: data, as: UTF8.self))
    case "connect": try Sidecar().connect(Settings(values: ProcessInfo.processInfo.environment))
    case "daemon": daemon(try Settings(values: ProcessInfo.processInfo.environment))
    default: print("Usage: headless-sidecar snapshot|connect|daemon"); exit(1)
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1)
}
