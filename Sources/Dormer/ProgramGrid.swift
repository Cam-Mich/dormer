import DormerCore
import SwiftUI

struct ProgramGrid: View {
    @EnvironmentObject var library: Library
    let space: Space?

    private var shown: [Program] { space.map { s in library.programs.filter { $0.space == s } } ?? library.programs }

    var body: some View {
        if shown.isEmpty {
            ContentUnavailableView {
                Label("Nothing here yet", systemImage: "square.dashed")
            } description: { Text("Install a Windows program, or add one that's already inside this space.") } actions: {
                Button("Add\u{2026}") { library.sheet = .add(nil) }
                if let space { Button("Choose from Inside This Space\u{2026}") { library.pickProgram(in: space) } }
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 22, alignment: .top)], alignment: .leading, spacing: 26) {
                    ForEach(shown) { ProgramTile(program: $0) }
                }
                .padding(24)
            }
        }
    }
}

struct ProgramTile: View {
    @EnvironmentObject var library: Library
    let program: Program
    @State private var hovering = false

    private var issue: KnownIssue? { KnownIssue.find(name: program.name, steamAppID: program.steamAppID) }
    private var isOpen: Bool { library.running.contains(program) }
    private var isStarting: Bool { library.starting.contains(program.id) && !isOpen }

    private var caption: String {
        if isOpen { return "Open" }
        if isStarting { return "Starting\u{2026}" }
        switch program.status {
        case .ready: return program.size > 0 ? program.size.formatted(.byteCount(style: .file)) : program.space.name
        case .needsUpdate(let bytes): return bytes > 0 ? "Needs update (\(bytes.formatted(.byteCount(style: .file))))" : "Needs update"
        case .notInstalled: return "Not finished installing"
        }
    }
    private var action: String {
        if case .needsUpdate = program.status { return "Update and Play" }
        return program.steamAppID == nil ? "Open" : "Play"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { library.play(program) } label: { cover }
                .buttonStyle(.plain).disabled(isStarting)
                .accessibilityLabel("\(action) \(program.name)")
                .onHover { hovering = $0 }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(program.name).fontWeight(.semibold).lineLimit(2)
                    HStack(spacing: 5) {
                        if isOpen { Circle().fill(.green).frame(width: 7, height: 7) }
                        Text(caption).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .contextMenu {
            Button(action) { library.play(program) }
            if program.kind == .pinned { Button("Remove from Library") { library.perform { try program.space.unpin(program) } } }
            if let issue { Link(issue.title, destination: issue.link) }
            Divider()
            SpaceMenu(space: program.space)
        }
    }

    private var cover: some View {
        Color.clear.aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                if let art = program.artwork, let image = NSImage(contentsOf: art) {
                    Image(nsImage: image).resizable().scaledToFill()
                } else if let logo = Logos.image(for: program) {
                    LinearGradient(colors: [.white, Color(white: 0.86)], startPoint: .top, endPoint: .bottom)
                    Image(nsImage: logo).resizable().interpolation(.high).scaledToFit().frame(maxWidth: min(104, logo.size.width))
                } else {
                    LinearGradient(colors: [.indigo, .blue.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(program.name.prefix(1)).font(.system(size: 64, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                }
            }
            .overlay {
                if hovering || isStarting {
                    Color.black.opacity(0.45)
                    if isStarting { ProgressView().controlSize(.large).tint(.white) }
                    else { Label(action, systemImage: "play.fill").font(.headline).foregroundStyle(.white) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .shadow(radius: hovering ? 8 : 3, y: 2)
            .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

/// Logos already read from Windows programs, so scrolling doesn't read them again.
@MainActor
enum Logos {
    private static var cache: [URL: NSImage?] = [:]
    static func image(for program: Program) -> NSImage? {
        guard let file = program.icon else { return nil }
        if let known = cache[file] { return known }
        let image = WindowsIcon.image(for: file).map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        cache[file] = .some(image)
        return image
    }
}
