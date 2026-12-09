import Foundation
let pid = Int32(CommandLine.arguments[2])!
let status = AutomationStatus(state: "paused-failures", reason: "attempt limit", attempts: 3,
                              lastFailure: ConnectionFailure(domain: "SidecarErrorDomain", code: -501, message: "virtual display failed"), nextDelay: 5)
guard let birth = processStartTime(pid) else { fatalError("fixture process is not running") }
try RuntimeStatus(processID: pid, processStartedAt: birth, updatedAt: Date(), maximumAge: 120, status: status)
    .save(to: URL(fileURLWithPath: CommandLine.arguments[1]))
