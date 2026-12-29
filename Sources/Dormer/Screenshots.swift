#if DEBUG
import AppKit
import DormerCore
import SwiftUI

/// Draws each screen to a PNG without showing it, for checking layouts and for the README.
/// Usage: DORMER_SHOTS=/some/folder .build/debug/Dormer
@MainActor
enum Screenshots {
    static func save(to folder: String) {
        Task {
            let library = Library()
            try? await Task.sleep(for: .seconds(2))
            @MainActor func setup(_ change: @MainActor (inout Library.Setup) -> Void) -> Library {
                let l = Library(); var s = Library.Setup(name: "Windows Steam", withSteam: true); change(&s); l.setup = s; return l
            }
            for space in [nil] + library.spaces.map(Optional.some) {
                await shoot("library \(space?.name ?? "all")", ProgramGrid(space: space).environmentObject(library).frame(width: space == nil ? 760 : 590, height: 330), folder)
            }
            await shoot("add-steam", AddSheet().environmentObject(library), folder)
            await shoot("add-program", AddSheet(installer: URL(fileURLWithPath: "/tmp/ExampleSetup.exe")).environmentObject(library), folder)
            if let space = library.spaces.first(where: \.hasSteam) ?? library.spaces.first { await shoot("settings", SpaceSettings(space: space).environmentObject(library), folder) }
            await shoot("setup", SetupSheet().environmentObject(setup { $0.progress = .init(stage: .installBasics, detail: "This takes about three minutes.") }), folder)
            await shoot("setup-download", SetupSheet().environmentObject(setup { $0.progress = .init(stage: .download, fraction: 0.4) }), folder)
            await shoot("failed", SetupSheet().environmentObject(setup { $0.error = DormerError("Steam didn't install properly. Check your internet connection and try again.", log: URL(fileURLWithPath: "/tmp/x")) }), folder)
            await shoot("done", SetupSheet().environmentObject(setup { $0.finished = true }), folder)
            await shoot("welcome", WelcomeView().environmentObject(library).frame(width: 700, height: 420), folder)
            exit(0)
        }
    }

    private static func shoot(_ name: String, _ view: some View, _ folder: String) async {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        try? await Task.sleep(for: .milliseconds(400))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }
}
#endif
