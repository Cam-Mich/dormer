import SwiftUI

@main
struct DormerApp: App {
    @StateObject private var library = Library()

    #if DEBUG
    init() { if let folder = ProcessInfo.processInfo.environment["DORMER_SHOTS"] { Screenshots.save(to: folder) } }
    #endif

    var body: some Scene {
        Window("Dormer", id: "main") {
            ContentView().environmentObject(library).frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 1000, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add\u{2026}") { library.sheet = .add(nil) }.keyboardShortcut("n")
            }
        }
    }
}
