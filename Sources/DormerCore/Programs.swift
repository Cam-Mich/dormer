import Foundation

public struct Program: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case steam, steamGame(Int), shortcut, pinned }
    public enum Status: Hashable, Sendable { case ready, needsUpdate(Int64), notInstalled }

    public let space: Space
    public let name: String
    public let kind: Kind
    public let windowsPath: String
    public var artwork: URL?
    /// The Windows file whose built-in logo to show when there's no artwork.
    public var icon: URL?
    public var status: Status = .ready
    public var size: Int64 = 0
    /// Text that appears in the process list while this program is open.
    public var processHint = ""

    public var id: String { "\(space.id)|\(kind)|\(windowsPath)|\(name)" }
    public var steamAppID: Int? { if case .steamGame(let id) = kind { return id }; return nil }

    @MainActor
    public func launch() async throws {
        switch kind {
        case .steam:
            if Running.now().contains(space) { try await space.start(windowsPath, arguments: "steam://open/main", id: "steam") }
            else { try await space.open() }
        case .steamGame(let app): try await space.start(windowsPath, arguments: "-applaunch \(app)", id: "steam-\(app)")
        case .shortcut, .pinned: try await space.start(windowsPath, id: name.lowercased())
        }
    }
}

/// A snapshot of which Windows programs are open.
public struct Running: Sendable {
    let commands: [String]
    public static let none = Running(commands: [])

    public static func now() -> Running {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "command="]
        process.standardOutput = pipe
        guard (try? process.run()) != nil else { return Running(commands: []) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Running(commands: String(decoding: data, as: UTF8.self).components(separatedBy: "\n"))
    }

    public func contains(_ space: Space) -> Bool {
        // macOS lists /tmp and /var programs under /private, but Foundation leaves that part off.
        func plain(_ s: String) -> Substring { s.hasPrefix("/private/") ? s.dropFirst(8) : s[...] }
        let server = plain(space.shared.appendingPathComponent("wine").path)
        return commands.contains { $0.contains("wineserver") && plain($0).hasPrefix(server) }
    }
    public func contains(_ program: Program) -> Bool {
        guard !program.processHint.isEmpty, contains(program.space) else { return false }
        return commands.contains { $0.range(of: program.processHint, options: .caseInsensitive) != nil && !$0.contains("dormer\\") }
    }
}

extension Space {
    static let steamPath = "C:\\Program Files (x86)\\Steam\\steam.exe"
    var steamFolder: URL { driveC.appendingPathComponent("Program Files (x86)/Steam") }
    public var hasSteam: Bool { FileManager.default.fileExists(atPath: steamFolder.appendingPathComponent("steam.exe").path) }

    public func programs() -> [Program] {
        var found: [Program] = []
        if hasSteam {
            found += steamGames()
            found.append(Program(space: self, name: "Steam", kind: .steam, windowsPath: Space.steamPath, icon: macURL(forWindowsPath: Space.steamPath),
                                 processHint: "\\Steam\\steam.exe"))
        }
        found += shortcuts().filter { !(hasSteam && $0.name.hasPrefix("Steam")) }
        found += pinned.map { Program(space: self, name: $0.name, kind: .pinned, windowsPath: $0.path, icon: macURL(forWindowsPath: $0.path), processHint: $0.path) }
        return found
    }

    func steamGames() -> [Program] {
        let apps = steamFolder.appendingPathComponent("steamapps")
        let files = (try? FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("appmanifest_") && $0.pathExtension == "acf" }
            .compactMap { (try? String(contentsOf: $0, encoding: .utf8)).flatMap { steamGame(VDF.parse($0)) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func steamGame(_ manifest: VDF) -> Program? {
        guard let state = manifest["AppState"], let id = state["appid"]?.int, id != 228980, // shared runtimes, not a game
              let name = state["name"]?.string else { return nil }
        let flags = state["StateFlags"]?.int ?? 0
        var game = Program(space: self, name: name, kind: .steamGame(Int(id)), windowsPath: Space.steamPath)
        game.size = state["SizeOnDisk"]?.int ?? 0
        let left = max(0, (state["BytesToDownload"]?.int ?? 0) - (state["BytesDownloaded"]?.int ?? 0))
        game.status = flags & 4 == 0 ? .notInstalled : flags & 2 != 0 ? .needsUpdate(left) : .ready
        game.artwork = artwork(for: Int(id))
        game.processHint = "\\steamapps\\common\\\(state["installdir"]?.string ?? name)\\"
        return game
    }

    func artwork(for appID: Int) -> URL? {
        let folder = steamFolder.appendingPathComponent("appcache/librarycache/\(appID)")
        let files = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []
        for name in ["library_600x900.jpg", "library_capsule.jpg", "header.jpg", "library_header.jpg"] {
            if let match = files.first(where: { $0.lastPathComponent == name }) { return match }
        }
        return nil
    }

    /// Start menu entries that installers created.
    func shortcuts() -> [Program] {
        let users = driveC.appendingPathComponent("users")
        var folders = [driveC.appendingPathComponent("ProgramData/Microsoft/Windows/Start Menu/Programs")]
        for user in (try? FileManager.default.contentsOfDirectory(at: users, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? []
        where (try? user.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true {
            folders.append(user.appendingPathComponent("AppData/Roaming/Microsoft/Windows/Start Menu/Programs"))
        }
        var seen = Set<String>(), result: [Program] = []
        for folder in folders {
            for case let file as URL in FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) ?? .init()
            where file.pathExtension.lowercased() == "lnk" {
                let name = file.deletingPathExtension().lastPathComponent
                let skip = ["uninstall", "readme", "help", "website", "manual", "release notes", "support center"]
                guard !skip.contains(where: { name.lowercased().contains($0) }), seen.insert(name).inserted else { continue }
                result.append(Program(space: self, name: name, kind: .shortcut, windowsPath: windowsPath(for: file), icon: icon(forShortcut: file)))
            }
        }
        return result.sorted { $0.name < $1.name }
    }

    func icon(forShortcut file: URL) -> URL? {
        guard let shortcut = (try? Data(contentsOf: file)).flatMap(Shortcut.init) else { return nil }
        return [shortcut.icon, shortcut.target].compactMap { $0.flatMap(macURL) }.first {
            ["exe", "ico", "dll"].contains($0.pathExtension.lowercased()) && FileManager.default.fileExists(atPath: $0.path)
        }
    }

    // MARK: Programs the user picked by hand

    struct Pin: Codable, Equatable { let name: String; let path: String }
    private var pinFile: URL { shared.appendingPathComponent("dormer.json") }
    var pinned: [Pin] { (try? JSONDecoder().decode([Pin].self, from: Data(contentsOf: pinFile))) ?? [] }

    public func pin(_ file: URL) throws {
        let pin = Pin(name: file.deletingPathExtension().lastPathComponent, path: windowsPath(for: file))
        guard !pinned.contains(pin) else { return }
        try JSONEncoder().encode(pinned + [pin]).write(to: pinFile, options: .atomic)
    }
    public func unpin(_ program: Program) throws {
        try JSONEncoder().encode(pinned.filter { $0.path != program.windowsPath }).write(to: pinFile, options: .atomic)
    }

    /// Asks Steam to close itself so downloads and cloud saves finish cleanly; otherwise closes the space.
    @MainActor
    public func quit() async throws {
        let running = Running.now()
        guard running.contains(self) else { return }
        if hasSteam, running.commands.contains(where: { $0.contains("\\Steam\\steam.exe") }) {
            try await start(Space.steamPath, arguments: "-shutdown", id: "steam-quit")
        } else { try await forceQuit() }
    }
}
