import Foundation

func writeLaunchAgent(runner: String, destination: String) throws {
    let plist: [String: Any] = [
        "Label": "local.headless-sidecar",
        "ProgramArguments": ["/bin/bash", runner],
        "RunAtLoad": true, "KeepAlive": true, "ThrottleInterval": 30,
        "LimitLoadToSessionType": "Aqua",
        "StandardOutPath": "/dev/null", "StandardErrorPath": "/dev/null"
    ]
    let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    try data.write(to: URL(fileURLWithPath: destination), options: .atomic)
}
