import DormerCore
import SwiftUI
import UniformTypeIdentifiers

enum Selection: Hashable { case all, space(String) }

struct ContentView: View {
    @EnvironmentObject var library: Library
    @State private var selection: Selection? = .all

    private var space: Space? {
        if case .space(let id) = selection { return library.spaces.first { $0.id == id } }
        return nil
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Label("All Programs", systemImage: "square.grid.2x2").tag(Selection.all)
                if !library.spaces.isEmpty {
                    Section("Spaces") {
                        ForEach(library.spaces) { space in
                            HStack {
                                Label(space.name, systemImage: "macwindow")
                                Spacer()
                                if library.running.contains(space) {
                                    Circle().fill(.green).frame(width: 7, height: 7).help("Open").accessibilityLabel("Open")
                                }
                            }
                            .tag(Selection.space(space.id))
                            .contextMenu { SpaceMenu(space: space) }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
        } detail: {
            VStack(spacing: 0) {
                ForEach(library.problems) { ProblemBanner(problem: $0) }
                if let notice = library.notice { NoticeBanner(text: notice) }
                if library.spaces.isEmpty { WelcomeView() } else { ProgramGrid(space: space) }
            }
            .navigationTitle(space?.name ?? "All Programs")
            .toolbar {
                if let space {
                    ToolbarItemGroup {
                        if library.running.contains(space) {
                            Button("Quit", systemImage: "stop.circle") { library.perform { try await space.quit() } }
                                .help("Close Windows and everything open in \(space.name)")
                        }
                        Button("Settings", systemImage: "slider.horizontal.3") { library.sheet = .settings(space) }
                            .help("Graphics, files and other options for \(space.name)")
                    }
                }
                ToolbarItem {
                    Button("Add", systemImage: "plus") { library.sheet = .add(nil) }.help("Add Steam or a Windows program")
                }
            }
        }
        .dropDestination(for: URL.self) { files, _ in
            guard let file = files.first(where: { ["exe", "msi"].contains($0.pathExtension.lowercased()) }) else { return false }
            library.sheet = .add(file)
            return true
        }
        .sheet(item: $library.sheet) { sheet in
            switch sheet {
            case .add(let file): AddSheet(installer: file)
            case .settings(let space): SpaceSettings(space: space)
            }
        }
        .sheet(isPresented: .init(get: { library.setup != nil }, set: { if !$0 { library.setup = nil } })) { SetupSheet() }
        .alert("That didn't work", isPresented: .init(get: { library.alert != nil }, set: { if !$0 { library.alert = nil } })) {
            Button("OK") {}
        } message: { Text(library.alert ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in library.refresh() }
    }
}

struct SpaceMenu: View {
    @EnvironmentObject var library: Library
    let space: Space
    var body: some View {
        Button("Settings\u{2026}") { library.sheet = .settings(space) }
        Button("Add a Program from Inside\u{2026}") { library.pickProgram(in: space) }
        Button("Show Windows Files") { NSWorkspace.shared.open(space.driveC) }
        if library.running.contains(space) { Button("Quit") { library.perform { try await space.quit() } } }
    }
}

struct ProblemBanner: View {
    let problem: SystemProblem
    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(problem.title).bold()
                Text(problem.fix)
                if let command = problem.command { Text(command).font(.body.monospaced()).textSelection(.enabled) }
            }
            Spacer()
        }
        .padding(12).background(.orange.opacity(0.12))
    }
}

struct NoticeBanner: View {
    @EnvironmentObject var library: Library
    let text: String
    var body: some View {
        HStack {
            Image(systemName: "info.circle.fill").foregroundStyle(.blue)
            Text(text)
            Spacer()
            Button("Dismiss", systemImage: "xmark") { library.notice = nil }.labelStyle(.iconOnly).buttonStyle(.plain)
        }
        .padding(12).background(.blue.opacity(0.1))
    }
}

struct WelcomeView: View {
    @EnvironmentObject var library: Library
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "macwindow.on.rectangle").font(.system(size: 54)).foregroundStyle(.tint)
            Text("Run Windows programs on your Mac").font(.title.bold())
            Text("Start with Steam for games, or bring your own Windows installer.").foregroundStyle(.secondary)
            HStack {
                Button("Set Up Steam") { library.create(name: "Windows Steam", withSteam: true) }.buttonStyle(.borderedProminent)
                Button("Use an Installer\u{2026}") { library.sheet = .add(nil) }
            }
            .controlSize(.large).disabled(!library.problems.isEmpty)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(40)
    }
}
