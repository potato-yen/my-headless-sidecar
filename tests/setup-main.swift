import Foundation
func check(_ value: Bool) { precondition(value) }
@main struct SetupTests {
 static func main() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let config = root.appendingPathComponent("config.sh")
    func run(_ devices: [[String]], _ answers: [String]) throws -> Bool {
        var scans = devices; var input = answers
        return try interactiveSetup(config: config, environment: ["POLL_INTERVAL":"7"], discover: {
            scans.removeFirst()
        }, read: { input.isEmpty ? nil : input.removeFirst() }, write: { _ in }, prompt: { _ in })
    }
    let name = "Joe's iPad $(touch /tmp/never-run)"
    check(try run([[name]], ["", "2", ""]))
    let text = try String(contentsOf: config, encoding: .utf8)
    check(text.contains("CONNECTION_MODE='wireless'"))
    check(text.contains("POLL_INTERVAL=7.0"))
    let shell = Process(); shell.executableURL = URL(fileURLWithPath:"/bin/bash")
    shell.arguments = ["-c", "source \"$1\"; printf '%s' \"$IPAD_NAME\"", "test", config.path]
    let pipe = Pipe(); shell.standardOutput = pipe; try shell.run(); shell.waitUntilExit()
    check(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) == name)
    check(!(try run([["one", "two"]], ["q"])))
    check(try String(contentsOf: config, encoding: .utf8) == text)
    check(try run([[], ["one", "two"]], ["r", "bad", "3", "2", "3", "y"]))
    check(try String(contentsOf: config, encoding: .utf8).contains("IPAD_NAME='two'"))
    check(!(try run([["same", "same"]], ["q"])))
    check(!(try run([["one"]], [])))
    var recoveryAnswers = ["", "", ""]
    check(try interactiveSetup(config: config, environment: ["POLL_INTERVAL":"0", "BACKOFF_MAX":"bad"], discover: { ["one"] },
                               read: { recoveryAnswers.removeFirst() }, write: { _ in }, prompt: { _ in }))
    check(try String(contentsOf: config, encoding: .utf8).contains("POLL_INTERVAL=5.0"))
    print("All interactive setup tests passed")
 }
}
