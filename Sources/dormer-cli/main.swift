import DormerCore
import Foundation

// A small command-line version, mainly for testing. Set DORMER_ROOT to use a different folder of spaces.
let args = Array(CommandLine.arguments.dropFirst())
let env = ProcessInfo.processInfo.environment
let store = env["DORMER_ROOT"].map { SpaceStore(root: URL(fileURLWithPath: $0), cache: SpaceStore.standard.cache) } ?? .standard

func space(_ name: String?) throws -> Space {
    guard let found = store.spaces().first(where: { $0.name == name }) else { throw DormerError("No space called \(name ?? "?").") }
    return found
}
do {
    switch args.first {
    case "check": let p = SystemProblem.find(); print(p.isEmpty ? "ok" : p.map(\.title).joined(separator: "\n"))
    case "list":
        let running = Running.now()
        for s in store.spaces() {
            print("\(s.name) [\(s.graphics.title)]\(running.contains(s) ? " (open)" : "")")
            for p in s.programs() { print("  \(p.name) | \(p.status) | art: \(p.artwork != nil)\(running.contains(p) ? " | open" : "")") }
        }
    case "create" where args.count > 1:
        let work = Task {
            try await store.create(name: args[1], withSteam: args.contains("--steam")) { p in
                if p.fraction == nil || p.fraction == 0 { print("- \(p.stage.title)") }
            }
        }
        // For testing that a cancelled setup cleans up after itself.
        if let i = args.firstIndex(of: "--cancel-after"), args.count > i + 1, let seconds = Double(args[i + 1]) {
            Task { try? await Task.sleep(for: .seconds(seconds)); work.cancel() }
        }
        let made = try await work.value
        print("created \(made.url.path)")
    case "play" where args.count > 2:
        let s = try space(args[1])
        guard let p = s.programs().first(where: { $0.name == args[2] }) else { throw DormerError("No program called \(args[2]).") }
        try await p.launch()
    case "run" where args.count > 2: let s = try space(args[1]); try await s.open(files: [URL(fileURLWithPath: args[2])])
    case "quit" where args.count > 1: try await space(args[1]).quit()
    default: print("usage: dormer-cli check | list | create NAME [--steam] | play SPACE PROGRAM | run SPACE FILE | quit SPACE")
    }
} catch {
    print("error: \(error.localizedDescription)")
    if let log = (error as? DormerError)?.log { print("log: \(log.path)") }
    exit(1)
}
