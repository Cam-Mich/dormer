import Foundation

public struct SystemProblem: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let fix: String
    public let command: String?

    public static func find() -> [SystemProblem] {
        var problems: [SystemProblem] = []
        var arm: Int32 = 0, size = MemoryLayout<Int32>.size
        sysctlbyname("hw.optional.arm64", &arm, &size, nil, 0)
        if arm != 1 {
            problems.append(.init(id: "chip", title: "This Mac has an Intel chip", fix: "Dormer needs a Mac with Apple silicon (M1 or newer).", command: nil))
        }
        if !ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 14, minorVersion: 6, patchVersion: 0)) {
            problems.append(.init(id: "macos", title: "macOS is too old", fix: "Update to macOS 14.6 or later in System Settings.", command: nil))
        }
        if arm == 1, !FileManager.default.fileExists(atPath: "/Library/Apple/usr/libexec/oah/libRosettaRuntime") {
            problems.append(.init(id: "rosetta", title: "Rosetta isn't installed",
                                  fix: "Windows programs need Apple's Rosetta. Paste this into Terminal, then reopen Dormer:",
                                  command: "softwareupdate --install-rosetta"))
        }
        return problems
    }

    /// True when iCloud would upload everything in this folder, including whole games.
    public static func syncsToICloud(_ folder: URL) -> Bool {
        let values = try? folder.resolvingSymlinksInPath().resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemIsExcludedFromSyncKey])
        return values?.isUbiquitousItem == true && values?.ubiquitousItemIsExcludedFromSync != true
    }
}
