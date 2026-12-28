import Foundation

public struct SetupProgress: Sendable, Equatable {
    public enum Stage: Int, CaseIterable, Sendable {
        case download, build, startWindows, installBasics, finish
        public var title: String {
            switch self {
            case .download: "Download the Windows engine"
            case .build: "Build the space"
            case .startWindows: "Start Windows for the first time"
            case .installBasics: "Install Steam, fonts and Microsoft files"
            case .finish: "Finish up"
            }
        }
    }
    public var stage: Stage
    public var fraction: Double?
    public var detail: String
    public init(stage: Stage, fraction: Double? = nil, detail: String = "") {
        self.stage = stage; self.fraction = fraction; self.detail = detail
    }
}

public struct SpaceStore: Sendable {
    /// The same folders Sikarugir Creator uses, so both apps see the same spaces.
    public let root: URL
    public let cache: URL
    public static let standard = SpaceStore(
        root: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Sikarugir"),
        cache: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Sikarugir"))
    public init(root: URL, cache: URL) { self.root = root.resolvingSymlinksInPath(); self.cache = cache.resolvingSymlinksInPath() }

    public func spaces() -> [Space] {
        ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "app" }.map(Space.init).filter(\.isValid)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func nameProblem(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "Give it a name." }
        if trimmed.hasPrefix(".") || trimmed.contains(where: { "/:\\\"%".contains($0) }) { return "Names can't start with a dot or contain / : \\ \" or %." }
        if FileManager.default.fileExists(atPath: root.appendingPathComponent("\(trimmed).app").path) { return "You already have a space called \(trimmed)." }
        return nil
    }

    /// Builds in a hidden folder and moves the result into place at the end, so a failed or
    /// cancelled setup never leaves a half-working space behind.
    public func create(name rawName: String, withSteam: Bool, progress: @escaping @Sendable (SetupProgress) -> Void) async throws -> Space {
        let name = rawName.trimmingCharacters(in: .whitespaces), fm = FileManager.default
        if let problem = nameProblem(name) { throw DormerError(problem) }
        if let problem = SystemProblem.find().first { throw DormerError("\(problem.title). \(problem.fix) \(problem.command ?? "")") }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        if SystemCheck.freeSpace(at: root) < 6_000_000_000 { throw DormerError("You need at least 6 GB of free space to set this up.") }

        progress(.init(stage: .download, fraction: 0))
        let engine = try await Component.engine.fetch(into: cache.appendingPathComponent("Engines")) { progress(.init(stage: .download, fraction: $0 * 0.6)) }
        let template = try await templateApp { progress(.init(stage: .download, fraction: 0.6 + $0 * 0.4)) }

        progress(.init(stage: .build))
        let staging = root.appendingPathComponent(".dormer-\(UUID().uuidString)")
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        let space = Space(url: staging.appendingPathComponent("\(name).app"))
        let log = fm.temporaryDirectory.appendingPathComponent("Dormer setup \(name).log")
        try? fm.removeItem(at: log)
        do {
            try fm.copyItem(at: template, to: space.url) // instant on APFS
            try await unpack(engine, into: staging, log: log)
            try fm.moveItem(at: staging.appendingPathComponent("wswine.bundle"), to: space.shared.appendingPathComponent("wine"))
            try fm.createDirectory(at: space.prefix, withIntermediateDirectories: true)
            try space.update(["CFBundleName": name, "CFBundleIdentifier": "com.SikarugirNavyWrapper.\(UUID().uuidString.prefix(8))",
                              "D3DMETAL": 1, "DXVK": 0])

            progress(.init(stage: .startWindows))
            try await space.wine(["wineboot", "--init"], log: log)
            try await space.wineserver("-w")
            guard fm.fileExists(atPath: space.driveC.appendingPathComponent("windows/system32/kernel32.dll").path) else {
                throw DormerError("Windows didn't start up properly.", log: log)
            }
            if withSteam {
                progress(.init(stage: .installBasics, detail: "This takes about three minutes."))
                try await installSteam(in: space, log: log)
            }
            progress(.init(stage: .finish))
            let final = root.appendingPathComponent("\(name).app")
            try fm.moveItem(at: space.url, to: final)
            try? fm.removeItem(at: staging)
            return Space(url: final)
        } catch {
            if fm.fileExists(atPath: space.wineBin.path) { let s = space; await Task.detached { try? await s.forceQuit() }.value }
            try? fm.removeItem(at: staging)
            if error is DormerError || error is CancellationError { throw error }
            throw DormerError(error.localizedDescription, log: log)
        }
    }

    private func installSteam(in space: Space, log: URL) async throws {
        let source = try await Component.winetricks.fetch(into: cache.appendingPathComponent("Dormer")) { _ in }
        let script = space.shared.appendingPathComponent("winetricks")
        let text = await Winetricks.refreshMicrosoftFingerprints(try String(contentsOf: source, encoding: .utf8))
        try Data(text.utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try await Shell.run("/bin/sh", [script.path, "-q", "steam"], environment: space.toolEnvironment(), directory: space.shared, log: log)
        try await space.wineserver("-w")
        // The script can report success without doing anything, so check for the result itself.
        let helper = space.steamFolder.appendingPathComponent("bin/cef")
        guard space.hasSteam, FileManager.default.fileExists(atPath: helper.path) else {
            throw DormerError("Steam didn't install properly. Check your internet connection and try again.", log: log)
        }
        try space.setStartupProgram(Space.steamPath)
    }

    private func templateApp(progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let fm = FileManager.default, folder = cache.appendingPathComponent("Template")
        let app = folder.appendingPathComponent(Component.template.file.replacingOccurrences(of: ".tar.xz", with: ".app"))
        if fm.fileExists(atPath: app.appendingPathComponent("Contents/Info.plist").path) { return app }
        let archive = try await Component.template.fetch(into: cache.appendingPathComponent("Dormer"), progress: progress)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try await unpack(archive, into: folder, log: nil)
        guard fm.fileExists(atPath: app.path) else { throw DormerError("The app template couldn't be unpacked.") }
        return app
    }

    private func unpack(_ archive: URL, into folder: URL, log: URL?) async throws {
        let result = try await Shell.run("/usr/bin/tar", ["-xJf", archive.path, "-C", folder.path], log: log)
        guard result.status == 0 else { throw DormerError("Couldn't unpack \(archive.lastPathComponent).", log: log) }
    }

    @MainActor
    public func moveToTrash(_ space: Space) async throws {
        guard space.url.deletingLastPathComponent().path == root.path else { throw DormerError("\(space.name) isn't in Dormer's folder.") }
        if Running.now().contains(space) { throw DormerError("Quit \(space.name) first.") }
        try FileManager.default.trashItem(at: space.url, resultingItemURL: nil)
    }
}

public enum SystemCheck {
    public static func freeSpace(at url: URL) -> Int64 {
        (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? .max
    }
}
