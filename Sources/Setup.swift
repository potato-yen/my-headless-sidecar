import Foundation

// Discovery and terminal I/O are injected so the workflow can be tested without Sidecar.
@discardableResult
func interactiveSetup(config: URL, environment: [String: String], discover: () throws -> [String],
                      read: () -> String? = { readLine() }, write: (String) -> Void = { print($0) },
                      prompt: (String) -> Void = { FileHandle.standardOutput.write(Data(($0 + " ").utf8)) }) throws -> Bool {
    func answer(_ question: String) -> String? {
        prompt(question)
        return read()?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    write("Headless Sidecar 設定（輸入 q 取消，原設定不變）")
    var names: [String] = []
    while names.isEmpty {
        do {
            let found = try discover()
            let counts = Dictionary(grouping: found, by: { $0 })
            names = found.filter { counts[$0]?.count == 1 }
            if counts.values.contains(where: { $0.count > 1 }) {
                write("偵測到同名裝置，請先在 iPad 更改名稱；同名裝置不會列為選項。")
            }
        } catch { write("偵測失敗：\(error)") }
        if names.isEmpty {
            guard let input = answer("找不到可選裝置。請開蓋解鎖 iPad，確認連線條件。r 重新偵測 / q 稍後設定："), input.lowercased() == "r" else { return false }
        }
    }
    for (index, name) in names.enumerated() { write("  \(index + 1). \(name)") }
    var selected: String?
    while selected == nil {
        guard let input = answer("選擇 iPad\(names.count == 1 ? " [1]" : "")："), input.lowercased() != "q" else { return false }
        if input.isEmpty && names.count == 1 { selected = names[0] }
        else if let index = Int(input), (1...names.count).contains(index) { selected = names[index - 1] }
        else { write("請輸入清單中的編號。") }
    }
    let modes: [ConnectionMode] = [.auto, .wireless, .wired]
    let existing = ConnectionMode(rawValue: environment["CONNECTION_MODE"] ?? "") ?? .auto
    let defaultIndex = modes.firstIndex(of: existing)! + 1
    write("連線模式：1. 自動選擇  2. 無線  3. 有線")
    var mode: ConnectionMode?
    while mode == nil {
        guard let input = answer("選擇模式 [\(defaultIndex)]："), input.lowercased() != "q" else { return false }
        if input.isEmpty { mode = existing }
        else if let index = Int(input), (1...modes.count).contains(index) { mode = modes[index - 1] }
        else { write("請輸入 1、2 或 3。") }
    }
    var values = environment
    for key in ["POLL_INTERVAL", "BACKOFF_MAX"] {
        if let raw = values[key] {
            if let number = Double(raw), number.isFinite, (1...86400).contains(number) { continue }
            write("既有 \(key) 無效，將使用預設值。")
            values.removeValue(forKey: key)
        }
    }
    values["IPAD_NAME"] = selected!; values["CONNECTION_MODE"] = mode!.rawValue
    let settings = try Settings(values: values)
    guard let confirm = answer("目標：\(settings.name)；模式：\(settings.mode.rawValue)。儲存設定？[Y/n]"),
          confirm.isEmpty || confirm.lowercased() == "y" else { return false }
    func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    let content = """
    # Managed by sidecar.sh setup; advanced settings may be edited manually.
    IPAD_NAME=\(quote(settings.name))
    CONNECTION_MODE=\(quote(settings.mode.rawValue))
    POLL_INTERVAL=\(settings.poll)
    BACKOFF_MAX=\(settings.maximum)

    """
    try content.write(to: config, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: config.path)
    write("設定已儲存。")
    return true
}
