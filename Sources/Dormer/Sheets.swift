import DormerCore
import SwiftUI
import UniformTypeIdentifiers

struct AddSheet: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    enum Choice { case steam, installer }

    @State private var choice: Choice = .steam
    @State private var name = "Windows Steam"
    @State private var target = ""      // empty means a new space
    @State private var picking = false
    @State var installer: URL?

    private var existing: Space? { library.spaces.first { $0.id == target } }
    private var problem: String? { existing != nil && choice == .installer ? nil : library.store.nameProblem(name) }
    private var ready: Bool { problem == nil && library.problems.isEmpty && (choice == .steam || installer != nil) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What would you like to add?").font(.title2.bold())
            HStack(spacing: 12) {
                option(.steam, "Steam", "Play Windows games from your Steam library.", "gamecontroller")
                option(.installer, "A Windows program", "Use an installer you downloaded (.exe or .msi).", "shippingbox")
            }
            if choice == .installer {
                HStack {
                    Text(installer?.lastPathComponent ?? "No installer chosen").foregroundStyle(installer == nil ? .secondary : .primary).lineLimit(1)
                    Spacer()
                    Button("Choose\u{2026}") { picking = true }
                }
                Picker("Install in", selection: $target) {
                    Text("A new space (recommended)").tag("")
                    ForEach(library.spaces) { Text($0.name).tag($0.id) }
                }
            }
            if choice == .steam || existing == nil {
                TextField("Name", text: $name)
                if let problem { Text(problem).font(.callout).foregroundStyle(.red) }
            }
            Text(choice == .steam || existing == nil
                 ? "Each space is its own copy of Windows, so a problem in one can't break another. It uses about 4 GB plus whatever you install."
                 : "It will share this space with the programs already in it.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(choice == .steam ? "Set Up Steam" : "Install") { go() }.keyboardShortcut(.defaultAction).disabled(!ready)
            }
        }
        .padding(24).frame(width: 500)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.exe, UTType(filenameExtension: "msi") ?? .data]) { result in
            if case .success(let file) = result { installer = file; suggestName() }
        }
        .onAppear { if installer != nil { choice = .installer }; suggestName() }
        .onChange(of: choice) { suggestName() }
    }

    private func option(_ value: Choice, _ title: String, _ text: String, _ icon: String) -> some View {
        Button { choice = value } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.title2).foregroundStyle(.tint)
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading).padding(12)
            .background(choice == value ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(choice == value ? Color.accentColor : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(choice == value ? .isSelected : [])
    }

    private func suggestName() {
        let base = choice == .steam ? "Windows Steam" : installer.map(Space.suggestedName) ?? "My Program"
        name = base
        var n = 2
        while library.store.nameProblem(name) != nil, n < 50 { name = "\(base) \(n)"; n += 1 }
    }

    private func go() {
        if choice == .steam { library.create(name: name, withSteam: true) }
        else if let installer {
            if let existing { library.install(installer, in: existing) } else { library.create(name: name, withSteam: false, thenOpen: installer) }
        }
    }
}

struct SetupSheet: View {
    @EnvironmentObject var library: Library

    var body: some View {
        if let setup = library.setup {
            VStack(alignment: .leading, spacing: 16) {
                Text(setup.finished ? "\(setup.name) is ready" : setup.error != nil ? "Setup didn't finish" : "Setting up \(setup.name)").font(.title2.bold())
                if let error = setup.error {
                    Text(error.message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    Text("Nothing was left behind, so it's safe to try again.").foregroundStyle(.secondary)
                } else if setup.finished {
                    Text(setup.withSteam
                         ? "Next, open Steam from your library and sign in. The QR code in the Steam phone app is the easiest way. If macOS asks for permission, click Allow."
                         : "Your new space is in the sidebar.").fixedSize(horizontal: false, vertical: true)
                } else { steps(setup) }
                HStack {
                    if let log = setup.error?.log { Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([log]) } }
                    Spacer()
                    if setup.finished { Button("Done") { library.setup = nil }.keyboardShortcut(.defaultAction) }
                    else { Button(setup.error == nil ? "Cancel" : "Close") { library.cancelSetup() }.keyboardShortcut(.cancelAction) }
                }
            }
            .padding(24).frame(width: 430).interactiveDismissDisabled()
        }
    }

    private func steps(_ setup: Library.Setup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(SetupProgress.Stage.allCases.filter { setup.withSteam || $0 != .installBasics }, id: \.self) { stage in
                let now = setup.progress.stage
                HStack(alignment: .top, spacing: 10) {
                    Group {
                        if stage.rawValue < now.rawValue { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        else if stage == now { ProgressView().controlSize(.small) }
                        else { Image(systemName: "circle").foregroundStyle(.tertiary) }
                    }
                    .frame(width: 18, height: 18)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stage.title).foregroundStyle(stage.rawValue > now.rawValue ? .secondary : .primary)
                        if stage == now {
                            if let fraction = setup.progress.fraction { ProgressView(value: fraction) }
                            if !setup.progress.detail.isEmpty { Text(setup.progress.detail).font(.callout).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
    }
}

struct SpaceSettings: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    let space: Space
    @State private var graphics: Graphics = .d3dmetal
    @State private var performance = false
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(space.name).font(.title2.bold()).padding([.horizontal, .top], 24)
            Form {
                Section {
                    Picker("Graphics", selection: $graphics) { ForEach(Graphics.allCases) { Text($0.title).tag($0) } }
                    Text(graphics.summary).font(.callout).foregroundStyle(.secondary)
                    Toggle("Show frame rate and performance", isOn: $performance)
                    if library.running.contains(space) {
                        Label("Quit and reopen \(space.name) for changes to take effect.", systemImage: "arrow.clockwise").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Section {
                    LabeledContent("Windows files") { Button("Show in Finder") { NSWorkspace.shared.open(space.driveC) } }
                    LabeledContent("Installed, but not in your library?") { Button("Choose Program\u{2026}") { library.pickProgram(in: space) } }
                    LabeledContent("Something stuck?") {
                        Button("Force Quit Everything") { library.perform { try await space.forceQuit() } }.disabled(!library.running.contains(space))
                    }
                }
                Section {
                    LabeledContent("Remove this space") {
                        Button("Move to Trash\u{2026}", role: .destructive) { confirming = true }.disabled(library.running.contains(space))
                    }
                }
            }
            .formStyle(.grouped)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }.padding([.horizontal, .bottom], 24)
        }
        .frame(width: 500, height: 500)
        .onAppear { graphics = space.graphics; performance = space.showsPerformance }
        .onChange(of: graphics) { if graphics != space.graphics { library.perform { [graphics] in try space.setGraphics(graphics) } } }
        .onChange(of: performance) { if performance != space.showsPerformance { library.perform { [performance] in try space.setShowsPerformance(performance) } } }
        .confirmationDialog("Move \(space.name) to the Trash?", isPresented: $confirming) {
            Button("Move to Trash", role: .destructive) { dismiss(); library.perform { try await library.store.moveToTrash(space) } }
        } message: { Text("This includes every game and program installed in it, and any saved games that aren't backed up online.") }
    }
}
