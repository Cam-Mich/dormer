import Foundation

public struct DormerError: LocalizedError {
    public let message: String
    public let log: URL?
    public init(_ message: String, log: URL? = nil) { self.message = message; self.log = log }
    public var errorDescription: String? { message }
}

public struct ShellResult: Sendable {
    public let status: Int32
    public let output: String
}

public enum Shell {
    /// A small, predictable environment. Windows programs should not see whatever
    /// happens to be set in the terminal or app that started Dormer.
    public static func cleanEnvironment() -> [String: String] {
        let current = ProcessInfo.processInfo.environment
        var env = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8",
                   "HOME": NSHomeDirectory(), "USER": NSUserName(), "LOGNAME": NSUserName()]
        env["TMPDIR"] = current["TMPDIR"] ?? NSTemporaryDirectory()
        return env
    }

    /// Output goes to a file, not a pipe: Wine leaves background processes behind
    /// that would keep a pipe open and make us wait forever.
    @discardableResult
    public static func run(_ executable: String, _ arguments: [String],
                           environment: [String: String]? = nil, directory: URL? = nil,
                           log: URL? = nil) async throws -> ShellResult {
        let fm = FileManager.default
        let out = log ?? fm.temporaryDirectory.appendingPathComponent("dormer-\(UUID().uuidString).log")
        if !fm.fileExists(atPath: out.path) { fm.createFile(atPath: out.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: out)
        let start = try handle.seekToEnd()
        defer { try? handle.close(); if log == nil { try? fm.removeItem(at: out) } }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment ?? cleanEnvironment()
        process.currentDirectoryURL = directory
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = handle
        process.standardError = handle

        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
                do { try process.run() } catch { process.terminationHandler = nil; done.resume(throwing: error) }
            }
        } onCancel: { if process.isRunning { process.terminate() } }
        try Task.checkCancellation()

        let reader = try FileHandle(forReadingFrom: out)
        defer { try? reader.close() }
        try reader.seek(toOffset: start)
        return ShellResult(status: status, output: String(decoding: try reader.readToEnd() ?? Data(), as: UTF8.self))
    }
}
