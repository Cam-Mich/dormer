import AppKit
import DormerCore
import SwiftUI

@MainActor
final class Library: ObservableObject {
    enum Sheet: Identifiable {
        case add(URL?), settings(Space)
        var id: String { switch self { case .add: "add"; case .settings(let s): s.id } }
    }
    struct Setup {
        var name: String
        var progress = SetupProgress(stage: .download, fraction: 0)
        var error: DormerError?
        var finished = false
        var withSteam: Bool
    }

    @Published var spaces: [Space] = []
    @Published var programs: [Program] = []
    @Published var running = Running.none
    @Published var starting: Set<String> = []
    @Published var problems: [SystemProblem] = []
    @Published var sheet: Sheet?
    @Published var setup: Setup?
    @Published var alert: String?
    @Published var notice: String?

    let store = SpaceStore.standard
    private var setupTask: Task<Void, Never>?
    private var timer: Timer?

    init() {
        problems = SystemProblem.find()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in if NSApp.isActive { self?.refresh() } }
        }
    }

    func refresh() {
        let store = store
        Task {
            let (spaces, programs, running) = await Task.detached {
                let spaces = store.spaces()
                return (spaces, spaces.flatMap { $0.programs() }, Running.now())
            }.value
            if self.spaces != spaces { self.spaces = spaces }
            if self.programs != programs { self.programs = programs }
            self.running = running
            starting = starting.filter { id in !programs.contains { $0.id == id && running.contains($0) } }
        }
    }

    func perform(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await work() } catch { alert = error.localizedDescription }
            refresh()
        }
    }

    func play(_ program: Program) {
        starting.insert(program.id)
        perform { [self] in
            do { try await program.launch() } catch { starting.remove(program.id); throw error }
        }
        // Steam can take a while to open, and some programs never show up in a way we can detect.
        Task { try? await Task.sleep(for: .seconds(75)); starting.remove(program.id) }
    }

    // MARK: Setting up a space

    func create(name: String, withSteam: Bool, thenOpen installer: URL? = nil) {
        sheet = nil
        setup = Setup(name: name, withSteam: withSteam)
        setupTask = Task {
            do {
                let space = try await store.create(name: name, withSteam: withSteam) { step in
                    Task { @MainActor in
                        guard let now = self.setup, !now.finished, step.stage.rawValue >= now.progress.stage.rawValue else { return }
                        self.setup?.progress = step
                    }
                }
                setup?.finished = true
                refresh()
                if let installer { setup = nil; install(installer, in: space) }
            } catch is CancellationError { setup = nil }
            catch { setup?.error = error as? DormerError ?? DormerError(error.localizedDescription) }
        }
    }
    func cancelSetup() { setupTask?.cancel(); if setup?.error != nil || setup?.finished == true { setup = nil } }

    func install(_ installer: URL, in space: Space) {
        sheet = nil
        notice = "The installer is opening. When it finishes, the program will appear in your library."
        perform { try await space.open(files: [installer]) }
    }

    func pickProgram(in space: Space) {
        let panel = NSOpenPanel()
        panel.directoryURL = space.driveC
        panel.allowedContentTypes = [.exe]
        panel.message = "Choose a program that's already installed in \(space.name)."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        perform { try space.pin(file) }
    }
}
