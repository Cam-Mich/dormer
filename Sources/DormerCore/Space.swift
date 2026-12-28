import AppKit
import Foundation

public enum Graphics: String, CaseIterable, Identifiable, Sendable {
    case d3dmetal, dxmt, dxvk
    public var id: String { rawValue }
    public var title: String {
        switch self { case .d3dmetal: "D3DMetal"; case .dxmt: "DXMT"; case .dxvk: "DXVK" }
    }
    public var summary: String {
        switch self {
        case .d3dmetal: "Made by Apple. Best first choice for newer games."
        case .dxmt: "Good for DirectX 10 and 11 games if D3DMetal has problems."
        case .dxvk: "Good for some desktop programs and older games."
        }
    }
}

/// One self-contained copy of Windows: a Sikarugir wrapper app with its own C: drive.
public struct Space: Identifiable, Hashable, Sendable {
    public let url: URL
    public init(url: URL) { self.url = url.resolvingSymlinksInPath().standardizedFileURL }

    public var id: String { url.path }
    public var name: String { url.deletingPathExtension().lastPathComponent }
    public var contents: URL { url.appendingPathComponent("Contents") }
    public var shared: URL { contents.appendingPathComponent("SharedSupport") }
    public var prefix: URL { shared.appendingPathComponent("prefix") }
    public var driveC: URL { prefix.appendingPathComponent("drive_c") }
    public var logs: URL { shared.appendingPathComponent("Logs") }
    var wineBin: URL { shared.appendingPathComponent("wine/bin") }
    var infoPlist: URL { contents.appendingPathComponent("Info.plist") }

    public var isValid: Bool {
        FileManager.default.fileExists(atPath: infoPlist.path)
            && FileManager.default.fileExists(atPath: wineBin.appendingPathComponent("wine").path)
    }

    // MARK: Settings (stored where Sikarugir's own launcher reads them)

    func setting(_ key: String) -> Any? { (NSDictionary(contentsOf: infoPlist) as? [String: Any])?[key] }

    func update(_ changes: [String: Any]) throws {
        guard var plist = NSDictionary(contentsOf: infoPlist) as? [String: Any] else {
            throw DormerError("Could not read the settings for \(name).")
        }
        plist.merge(changes) { $1 }
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: infoPlist, options: .atomic)
    }

    private func flag(_ key: String) -> Bool { (setting(key) as? NSNumber)?.boolValue ?? false }

    public var graphics: Graphics { flag("D3DMETAL") ? .d3dmetal : flag("DXVK") ? .dxvk : .dxmt }
    public func setGraphics(_ g: Graphics) throws {
        try update(["D3DMETAL": g == .d3dmetal ? 1 : 0, "DXVK": g == .dxvk ? 1 : 0])
    }
    public var showsPerformance: Bool { flag("METAL_HUD") }
    public func setShowsPerformance(_ on: Bool) throws { try update(["METAL_HUD": on ? 1 : 0]) }

    /// What opens when the space's own icon is double-clicked in Finder.
    public func setStartupProgram(_ windowsPath: String) throws {
        let path = windowsPath.replacingOccurrences(of: "\\", with: "/")
        try update(["Program Name and Path": path.hasPrefix("C:") ? String(path.dropFirst(2)) : path])
    }

    // MARK: Paths

    public func macURL(forWindowsPath path: String) -> URL? {
        guard path.lowercased().hasPrefix("c:\\") else { return nil }
        return driveC.appendingPathComponent(path.dropFirst(3).replacingOccurrences(of: "\\", with: "/"))
    }
    public func windowsPath(for file: URL) -> String {
        let path = file.resolvingSymlinksInPath().path, root = driveC.resolvingSymlinksInPath().path + "/"
        let relative = path.hasPrefix(root) ? "C:\\" + path.dropFirst(root.count) : "Z:" + path
        return relative.replacingOccurrences(of: "/", with: "\\")
    }

    // MARK: Running

    /// For setup tools only. Games go through Sikarugir's launcher, which adds the graphics settings.
    func toolEnvironment() -> [String: String] {
        var env = Shell.cleanEnvironment()
        let libraries = [shared.appendingPathComponent("wine/lib").path, contents.appendingPathComponent("Frameworks").path,
                         contents.appendingPathComponent("Frameworks/GStreamer.framework/Libraries").path, "/usr/lib"].joined(separator: ":")
        env["PATH"] = [wineBin.path, contents.appendingPathComponent("Configure.app/Contents/Resources").path, env["PATH"]!].joined(separator: ":")
        env["WINEPREFIX"] = prefix.path
        env["DYLD_FALLBACK_LIBRARY_PATH"] = libraries
        env["WINETRICKS_FALLBACK_LIBRARY_PATH"] = libraries // /bin/sh drops DYLD_ variables; winetricks restores them from this
        env["WINEMSYNC"] = "1"; env["WINEESYNC"] = "1"; env["WINEDEBUG"] = "-all"
        env["WINEDLLOVERRIDES"] = "winemenubuilder.exe=d"   // no stray .desktop files on the Mac
        return env
    }

    @discardableResult
    func wine(_ arguments: [String], log: URL? = nil) async throws -> ShellResult {
        try await Shell.run(wineBin.appendingPathComponent("wine").path, arguments, environment: toolEnvironment(), log: log)
    }

    /// `-w` waits for this space to finish; `-k` closes everything in it. Other spaces are not affected.
    func wineserver(_ flag: String) async throws {
        try await Shell.run(wineBin.appendingPathComponent("wineserver").path, [flag], environment: toolEnvironment())
    }

    public func forceQuit() async throws { try await wineserver("-k") }

    @MainActor
    public func open(files: [URL] = []) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.arguments = files.map(\.path)
        // Always a new instance: Sikarugir's launcher lingers while any other space is open,
        // and macOS would otherwise bring that idle copy forward instead of starting anything.
        config.createsNewApplicationInstance = true
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    /// Starts a Windows program through a one-line script, so it works whether or not the space is already open.
    @MainActor
    public func start(_ windowsPath: String, arguments: String = "", id: String) async throws {
        let folder = driveC.appendingPathComponent("dormer")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let script = folder.appendingPathComponent("\(id.filter { $0.isLetter || $0.isNumber || $0 == "-" }).bat")
        try Data(Space.script(windowsPath, arguments: arguments).utf8).write(to: script, options: .atomic)
        try await open(files: [script])
    }

    /// "AltiumDesigner24Setup.exe" becomes "AltiumDesigner24".
    public static func suggestedName(for installer: URL) -> String {
        let base = installer.deletingPathExtension().lastPathComponent
        let short = base.replacingOccurrences(of: "[ _.-]*(setup|installer|install)([ _.-]*(x64|x86|win64|win32|64bit))?$", with: "",
                                              options: [.regularExpression, .caseInsensitive])
        return short.isEmpty ? base : short
    }

    static func script(_ windowsPath: String, arguments: String) -> String {
        func escape(_ s: String) -> String { s.replacingOccurrences(of: "%", with: "%%") }
        let folder = windowsPath.lastIndex(of: "\\").map { String(windowsPath[..<$0]) } ?? "C:"
        return "@echo off\r\nchcp 65001 >nul\r\ncd /d \"\(escape(folder))\\\"\r\nstart \"\" \"\(escape(windowsPath))\" \(escape(arguments))\r\n"
    }
}
