import Foundation
import Testing
@testable import DormerCore

private func makeSpace() throws -> Space {
    let app = FileManager.default.temporaryDirectory.appendingPathComponent("dormer-test-\(UUID().uuidString)/My Space.app")
    let space = Space(url: app), fm = FileManager.default
    try fm.createDirectory(at: space.wineBin, withIntermediateDirectories: true)
    fm.createFile(atPath: space.wineBin.appendingPathComponent("wine").path, contents: nil)
    try fm.createDirectory(at: space.steamFolder.appendingPathComponent("steamapps"), withIntermediateDirectories: true)
    try PropertyListSerialization.data(fromPropertyList: ["D3DMETAL": 1, "DXVK": 0, "Keep": "me"], format: .xml, options: 0).write(to: space.infoPlist)
    return Space(url: app)
}
private func manifest(_ id: Int, _ name: String, flags: Int, need: Int = 0, have: Int = 0) -> String {
    "\"AppState\"\n{\n\t\"appid\"\t\"\(id)\"\n\t\"name\"\t\"\(name)\"\n\t\"StateFlags\"\t\"\(flags)\"\n\t\"installdir\"\t\"\(name) Dir\"\n\t\"BytesToDownload\"\t\"\(need)\"\n\t\"BytesDownloaded\"\t\"\(have)\"\n\t\"InstalledDepots\"\n\t{\n\t\t\"1\"\n\t\t{\n\t\t\t\"size\"\t\"8\"\n\t\t}\n\t}\n}\n"
}

@Test func parsesNestedSteamText() {
    let v = VDF.parse("// note\n\"Root\"\n{\n \"a\" \"C:\\\\Dir\"\n \"B\" { \"c\" \"say \\\"hi\\\"\" }\n}")
    #expect(v["root"]?["a"]?.string == "C:\\Dir")
    #expect(v["Root"]?["b"]?["C"]?.string == "say \"hi\"")
    #expect(VDF.parse("\"broken\" {")["broken"] == .group([:]))
    #expect(VDF.parse("") == .group([:]))
}

@Test func readsSteamGamesAndTheirState() throws {
    let space = try makeSpace(), s = space
    #expect(s.steamGame(VDF.parse(manifest(10, "Ready", flags: 4)))?.status == .ready)
    #expect(s.steamGame(VDF.parse(manifest(11, "Old", flags: 6, need: 100, have: 40)))?.status == .needsUpdate(60))
    #expect(s.steamGame(VDF.parse(manifest(12, "Partial", flags: 1026)))?.status == .notInstalled)
    #expect(s.steamGame(VDF.parse(manifest(228980, "Runtimes", flags: 4))) == nil)
    #expect(s.steamGame(VDF.parse("junk")) == nil)
    #expect(s.steamGame(VDF.parse(manifest(10, "Ready", flags: 4)))?.processHint == "\\steamapps\\common\\Ready Dir\\")
}

@Test func changingGraphicsKeepsOtherSettings() throws {
    let space = try makeSpace()
    for g in Graphics.allCases { try space.setGraphics(g); #expect(space.graphics == g) }
    try space.setStartupProgram("C:\\Program Files (x86)\\Steam\\steam.exe")
    #expect(space.setting("Program Name and Path") as? String == "/Program Files (x86)/Steam/steam.exe")
    #expect(space.setting("Keep") as? String == "me")
}

@Test func convertsPathsBothWays() throws {
    let space = try makeSpace(), file = space.driveC.appendingPathComponent("Games/A b/x.exe")
    #expect(space.windowsPath(for: file) == "C:\\Games\\A b\\x.exe")
    #expect(space.macURL(forWindowsPath: "C:\\Games\\A b\\x.exe")?.path == file.path)
    #expect(space.windowsPath(for: URL(fileURLWithPath: "/opt/x.exe")) == "Z:\\opt\\x.exe")
}

@Test func launchScriptsAreSafeAndCorrect() {
    let s = Space.script("C:\\100% Fun\\a.exe", arguments: "-applaunch 730")
    #expect(s.contains("start \"\" \"C:\\100%% Fun\\a.exe\" -applaunch 730\r\n"))
    #expect(s.contains("cd /d \"C:\\100%% Fun\\\"\r\n"))
}

@Test func tellsSpacesApart() throws {
    let a = try makeSpace(), b = try makeSpace()
    let running = Running(commands: ["\(a.shared.path)/wine/lib/wine/../../bin/wineserver", "C:\\x\\steamapps\\common\\Ready Dir\\game.exe"])
    #expect(running.contains(a)); #expect(!running.contains(b))
    #expect(running.contains(try #require(a.steamGame(VDF.parse(manifest(10, "Ready", flags: 4))))))
    #expect(!running.contains(try #require(b.steamGame(VDF.parse(manifest(10, "Ready", flags: 4))))))
}

@Test func onlyTrustsFingerprintsFromMicrosoft() {
    let hash = String(repeating: "AB", count: 32), old = String(repeating: "0", count: 64)
    #expect(Winetricks.fingerprint(in: URL(string: "https://download.visualstudio.microsoft.com/download/pr/x/\(hash)/VC.exe")!) == hash.lowercased())
    #expect(Winetricks.fingerprint(in: URL(string: "https://example.com/\(hash)/VC.exe")!) == nil)
    let script = "w_download https://aka.ms/vc14/vc_redist.x86.exe \(old)\nw_download https://aka.ms/vc14/vc_redist.x64.exe \(old)\n"
    let new = Winetricks.replaceFingerprint(in: script, arch: "x64", with: hash.lowercased())
    #expect(new.contains("x86.exe \(old)")); #expect(new.contains("x64.exe \(hash.lowercased())"))
}

@Test func checksNames() throws {
    let space = try makeSpace(), store = SpaceStore(root: space.url.deletingLastPathComponent(), cache: space.url)
    #expect(store.nameProblem("My Space") != nil); #expect(store.nameProblem(" ") != nil); #expect(store.nameProblem("a/b") != nil); #expect(store.nameProblem("../x") != nil)
    #expect(store.nameProblem("Games") == nil)
    #expect(store.spaces().map(\.name) == ["My Space"])
}

@Test func pinsProgramsOnce() throws {
    let space = try makeSpace(), file = space.driveC.appendingPathComponent("App/tool.exe")
    try space.pin(file); try space.pin(file)
    #expect(space.pinned.count == 1)
    try space.unpin(try #require(space.programs().first { $0.kind == .pinned }))
    #expect(space.pinned.isEmpty)
}

@Test func findsKnownIssues() {
    #expect(KnownIssue.find(name: "Altium Designer") == nil)
    #expect(KnownIssue.find(name: "Counter-Strike 2", steamAppID: 730)?.id == "cs2")
    #expect(KnownIssue.find(name: "Deadlock", steamAppID: 1422450) == nil)
}

@Test func recognisesSpacesInTemporaryFolders() {
    let space = Space(url: URL(fileURLWithPath: "/tmp/dormer-x/A.app"))
    #expect(Running(commands: ["/private/tmp/dormer-x/A.app/Contents/SharedSupport/wine/bin/wineserver"]).contains(space))
    #expect(!Running(commands: ["/private/tmp/dormer-x/B.app/Contents/SharedSupport/wine/bin/wineserver"]).contains(space))
}

@Test func anotherSpacesSteamDoesNotCount() throws {
    let a = try makeSpace(), b = try makeSpace()
    FileManager.default.createFile(atPath: b.steamFolder.appendingPathComponent("steam.exe").path, contents: nil)
    let steam = try #require(b.programs().first { $0.kind == .steam })
    #expect(!Running(commands: ["\(a.shared.path)/wine/bin/wineserver", "C:\\Program Files (x86)\\Steam\\steam.exe"]).contains(steam))
}

@Test func suggestsFriendlyNames() {
    func name(_ s: String) -> String { Space.suggestedName(for: URL(fileURLWithPath: "/x/\(s)")) }
    #expect(name("AltiumDesigner24Setup.exe") == "AltiumDesigner24")
    #expect(name("my-tool-installer-x64.exe") == "my-tool")
    #expect(name("Setup.exe") == "Setup")
    #expect(name("7z2501-x64.exe") == "7z2501-x64")
}

/// A tiny Windows program holding one icon, laid out the way real ones are.
private func programWithIcon(_ image: Data) -> Data {
    func le(_ n: Int, _ size: Int) -> Data { Data((0..<size).map { UInt8(truncatingIfNeeded: n >> (8 * $0)) }) }
    func folder(_ id: Int, _ value: Int) -> Data { Data(count: 12) + le(0, 2) + le(1, 2) + le(id, 4) + le(value, 4) }
    let sub = 0x8000_0000, address = 0x1000
    let group = le(0, 2) + le(1, 2) + le(1, 2) + Data([0, 0, 0, 0]) + le(1, 2) + le(32, 2) + le(image.count, 4) + le(7, 2)
    var r = Data(count: 12) + le(0, 2) + le(2, 2) + le(3, 4) + le(sub | 32, 4) + le(14, 4) + le(sub | 80, 4)  // types, 32 bytes
    r += folder(7, sub | 56) + folder(1033, 128) + folder(1, sub | 104) + folder(1033, 144)                  // names and languages
    r += le(address + 160 + group.count, 4) + le(image.count, 4) + le(0, 8) + le(address + 160, 4) + le(group.count, 4) + le(0, 8)
    r += group + image
    var head = Data(count: 0x200)
    head.replaceSubrange(0..<2, with: le(0x5A4D, 2)); head.replaceSubrange(0x3C..<0x40, with: le(0x40, 4))
    head.replaceSubrange(0x40..<0x44, with: le(0x4550, 4)); head.replaceSubrange(0x46..<0x48, with: le(1, 2))
    head.replaceSubrange(0x54..<0x56, with: le(240, 2)); head.replaceSubrange(0x58..<0x5A, with: le(0x20B, 2))
    head.replaceSubrange((0x58 + 128)..<(0x58 + 132), with: le(address, 4))
    head.replaceSubrange((0x58 + 240 + 8)..<(0x58 + 240 + 24), with: le(r.count, 4) + le(address, 4) + le(r.count, 4) + le(0x200, 4))
    return head + r
}

@Test func readsLogosFromPrograms() throws {
    let image = Data((0..<200).map { UInt8($0) }), program = programWithIcon(image)
    let icon = try #require(WindowsIcon.icons(inProgram: program).first)
    #expect(icon.suffix(200) == image)
    #expect(icon.count == 222)
    for length in 0..<program.count { _ = WindowsIcon.icons(inProgram: program.prefix(length)) } // damaged files must not crash
    for i in 0..<program.count { var bad = program; bad[i] = 0xFF; _ = WindowsIcon.icons(inProgram: bad) }
    #expect(WindowsIcon.icons(inProgram: Data("not a program".utf8)).isEmpty)
}

@Test func readsShortcutIcons() throws {
    func le(_ n: Int, _ size: Int) -> Data { Data((0..<size).map { UInt8(truncatingIfNeeded: n >> (8 * $0)) }) }
    let target = Data("C:\\App\\start.exe\0".utf8), icon = "C:\\App\\real.exe"
    var link = le(0x4C, 4) + Data(count: 16) + le(0xC2, 4) + Data(count: 52)
    link += le(28 + target.count, 4) + le(28, 4) + le(1, 4) + le(0, 4) + le(28, 4) + le(0, 8) + target
    link += le(icon.count, 2) + icon.data(using: .utf16LittleEndian)!
    let shortcut = try #require(Shortcut(link))
    #expect(shortcut.target == "C:\\App\\start.exe")
    #expect(shortcut.icon == icon)
    for length in 0..<link.count { _ = Shortcut(link.prefix(length)) }
}
