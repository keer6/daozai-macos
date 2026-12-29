import Foundation

/// Lists and runs the user's macOS Shortcuts via `/usr/bin/shortcuts` (zero extra permissions, zero shell interpolation).
public final class ShortcutsService: @unchecked Sendable {
    private let workQueue = DispatchQueue(label: "com.daozai.shortcuts-service", qos: .userInitiated)

    public init() {}

    public func listShortcuts() async -> [String] {
        await withCheckedContinuation { continuation in
            workQueue.async {
                let binary = "/usr/bin/shortcuts"
                guard FileManager.default.isExecutableFile(atPath: binary) else {
                    continuation.resume(returning: [])
                    return
                }
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: binary)
                proc.arguments = ["list"]
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                } catch {
                    continuation.resume(returning: [])
                    return
                }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                guard proc.terminationStatus == 0,
                      let output = String(data: data, encoding: .utf8)
                else {
                    continuation.resume(returning: [])
                    return
                }
                let names = output
                    .split(whereSeparator: \.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                continuation.resume(returning: names)
            }
        }
    }

    public func runShortcut(named name: String) async -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await withCheckedContinuation { continuation in
            workQueue.async {
                let binary = "/usr/bin/shortcuts"
                guard FileManager.default.isExecutableFile(atPath: binary) else {
                    continuation.resume(returning: false)
                    return
                }
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: binary)
                proc.arguments = ["run", trimmed]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }
}
