import CryptoKit
import Foundation

/// The exact third-party parts Dormer uses. They are downloaded from their own projects and
/// checked against these fingerprints; none of them are included in Dormer.
public struct Component: Sendable {
    public let name: String
    public let file: String
    public let url: URL
    public let sha256: String

    /// 10.0 is deliberate: Steam's window has been reported as solid black on the 11.0 engine.
    public static let engine = Component(
        name: "Windows engine", file: "WS12WineSikarugir10.0_8.tar.xz",
        url: URL(string: "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/WS12WineSikarugir10.0_8.tar.xz")!,
        sha256: "2a6bcf2a3bf13cddf825599b6bc1e3659cbf71e1282c6d77141a92f6ac8d4c68")
    public static let template = Component(
        name: "app template", file: "Template-1.0.31.tar.xz",
        url: URL(string: "https://github.com/Sikarugir-App/Template/releases/download/v1.0/Template-1.0.31.tar.xz")!,
        sha256: "39f8d3ee1bfbb6f106cddef7a6106159b49d4ac5427e7f138f1284e7091a81f5")
    public static let winetricks = Component(
        name: "setup scripts", file: "winetricks-5001b23e",
        url: URL(string: "https://raw.githubusercontent.com/Sikarugir-App/winetricks/5001b23e418d19926194ccdc883a9567ce945e99/src/winetricks")!,
        sha256: "5df099b93e5287fcb3072aca96045b1bdb37e1afbeec223a8e138bf47b20988b")

    public static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Returns a verified copy, downloading it only if there isn't a good one already.
    func fetch(into cache: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let fm = FileManager.default, target = cache.appendingPathComponent(file)
        if fm.fileExists(atPath: target.path) {
            if try Component.sha256(of: target) == sha256 { return target }
            try fm.removeItem(at: target)
        }
        try fm.createDirectory(at: cache, withIntermediateDirectories: true)
        let download = try await Downloader().download(url, progress: progress)
        defer { try? fm.removeItem(at: download) }
        guard try Component.sha256(of: download) == sha256 else {
            throw DormerError("The downloaded \(name) doesn't match its expected fingerprint, so it wasn't used. Try again later.")
        }
        try fm.moveItem(at: download, to: target)
        return target
    }
}

private final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private var done: CheckedContinuation<URL, Error>?
    private var progress: (@Sendable (Double) -> Void)?

    func download(_ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        self.progress = progress
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done = $0; task.resume() }
        } onCancel: { task.cancel() }
    }
    func urlSession(_: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite total: Int64) {
        if total > 0 { progress?(Double(totalBytesWritten) / Double(total)) }
    }
    func urlSession(_: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("dormer-\(UUID().uuidString)")
        do {
            let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw DormerError("The download server answered with error \(code). Try again later.") }
            try FileManager.default.moveItem(at: location, to: kept)
            finish(.success(kept))
        } catch { finish(.failure(error)) }
    }
    func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) { if let error { finish(.failure(error)) } }
    private func finish(_ result: Result<URL, Error>) { done?.resume(with: result); done = nil }
}

enum Winetricks {
    /// Microsoft replaces this runtime at the same address every few months, which makes the script's
    /// fingerprint go stale. Microsoft puts the real one in the redirect address, so use that instead.
    static func refreshMicrosoftFingerprints(_ script: String) async -> String {
        var script = script
        for arch in ["x86", "x64"] {
            var request = URLRequest(url: URL(string: "https://aka.ms/vc14/vc_redist.\(arch).exe")!, timeoutInterval: 20)
            request.httpMethod = "HEAD"
            guard let (_, response) = try? await URLSession.shared.data(for: request), let final = response.url,
                  let hash = fingerprint(in: final) else { continue }
            script = replaceFingerprint(in: script, arch: arch, with: hash)
        }
        return script
    }
    static func fingerprint(in url: URL) -> String? {
        guard url.scheme == "https", url.host == "download.visualstudio.microsoft.com" else { return nil }
        return url.pathComponents.first { $0.count == 64 && $0.allSatisfy(\.isHexDigit) }?.lowercased()
    }
    static func replaceFingerprint(in script: String, arch: String, with hash: String) -> String {
        script.replacingOccurrences(of: "(w_download https://aka\\.ms/vc14/vc_redist\\.\(arch)\\.exe )[0-9a-f]{64}",
                                    with: "$1\(hash)", options: .regularExpression)
    }
}
