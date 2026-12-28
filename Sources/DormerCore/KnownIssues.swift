import Foundation

/// Things worth knowing about a program that can't be fixed here. They appear only as a link in its right-click menu.
public struct KnownIssue: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let link: URL
    let words: [String]
    let steamAppID: Int?

    public static let all: [KnownIssue] = [
        KnownIssue(id: "cs2", title: "About CS2 and Anti-Cheat\u{2026}",
                   link: URL(string: "https://github.com/Sikarugir-App/Sikarugir/issues/301")!,
                   words: ["counter-strike 2", "cs2"], steamAppID: 730),
    ]

    public static func find(name: String, steamAppID: Int? = nil) -> KnownIssue? {
        all.first { issue in
            (steamAppID != nil && issue.steamAppID == steamAppID) || issue.words.contains { name.lowercased().contains($0) }
        }
    }
}
