import Foundation
import ImageIO

/// Reads the logo stored inside a Windows program, so Dormer doesn't need to include anyone's artwork.
public enum WindowsIcon {
    public static func image(for file: URL) -> CGImage? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        if file.pathExtension.lowercased() == "ico" { return decode(data) }
        return icons(inProgram: data).lazy.compactMap(decode).first
    }

    static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }.max { $0.width < $1.width }
    }

    /// Every size of the program's main icon, best first, each as a complete .ico file.
    /// Several are returned because macOS can't read all of the formats Windows allows.
    static func icons(inProgram data: Data) -> [Data] {
        let file = Bytes(data)
        guard file.u16(0) == 0x5A4D, let pe = file.u32(0x3C), file.u32(pe) == 0x4550,
              let sectionCount = file.u16(pe + 6), let optionalSize = file.u16(pe + 20), let magic = file.u16(pe + 24),
              let resources = file.u32(pe + 24 + (magic == 0x20B ? 112 : 96) + 16), resources != 0 else { return [] }

        func offset(_ address: Int) -> Int? {
            for i in 0..<sectionCount {
                let header = pe + 24 + optionalSize + 40 * i
                guard let size = file.u32(header + 8), let start = file.u32(header + 12),
                      let rawSize = file.u32(header + 16), let raw = file.u32(header + 20) else { return nil }
                if address >= start, address < start + max(size, rawSize) { return address - start + raw }
            }
            return nil
        }
        guard let base = offset(resources) else { return [] }

        let isFolder = 0x8000_0000
        func entries(_ folder: Int) -> [(id: Int, value: Int)] {
            let at = base + folder & ~isFolder
            guard let named = file.u16(at + 12), let numbered = file.u16(at + 14) else { return [] }
            return (0..<(named + numbered)).prefix(4096).compactMap { i in
                guard let id = file.u32(at + 16 + 8 * i), let value = file.u32(at + 20 + 8 * i) else { return nil }
                return (id, value)
            }
        }
        /// Resources are filed by type, then name, then language. This takes the first language.
        func contents(_ value: Int) -> Data? {
            var value = value
            for _ in 0..<2 where value & isFolder != 0 {
                guard let first = entries(value).first else { return nil }
                value = first.value
            }
            guard value & isFolder == 0, let address = file.u32(base + value), let size = file.u32(base + value + 4),
                  let start = offset(address) else { return nil }
            return file.slice(start, size)
        }

        let types = entries(0)
        guard let images = types.first(where: { $0.id == 3 }), let groups = types.first(where: { $0.id == 14 }),
              let main = entries(groups.value).first.flatMap({ contents($0.value) }) else { return [] }
        let imageEntries = entries(images.value), group = Bytes(main)

        let sizes = (0..<(group.u16(4) ?? 0)).compactMap { i -> (width: Int, depth: Int, bytes: Int, id: Int, header: Data)? in
            let at = 6 + 14 * i
            guard let header = group.slice(at, 8), let width = header.first, let depth = group.u16(at + 6),
                  let bytes = group.u32(at + 8), let id = group.u16(at + 12) else { return nil }
            return (width == 0 ? 256 : Int(width), depth, bytes, id, header)
        }
        return sizes.sorted { ($0.width, $0.depth, $0.bytes) > ($1.width, $1.depth, $1.bytes) }.compactMap { size in
            guard let image = imageEntries.first(where: { $0.id == size.id }).flatMap({ contents($0.value) }) else { return nil }
            func u32(_ n: Int) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: n >> (8 * $0)) } }
            return Data([0, 0, 1, 0, 1, 0]) + size.header + u32(image.count) + u32(22) + image
        }
    }
}

/// The parts of a Windows .lnk file that say which logo to show.
struct Shortcut {
    var target: String?
    var icon: String?

    init?(_ data: Data) {
        let file = Bytes(data)
        guard file.u32(0) == 0x4C, let flags = file.u32(0x14) else { return nil }
        var at = 0x4C
        if flags & 0x01 != 0 { at += 2 + (file.u16(at) ?? 0) }
        if flags & 0x02 != 0 {
            guard let size = file.u32(at), let info = file.slice(at, size).map(Bytes.init) else { return nil }
            if let kind = info.u32(8), kind & 1 != 0, let path = info.u32(16), let text = info.slice(path, size - path) {
                target = String(data: text.prefix { $0 != 0 }, encoding: .windowsCP1252)
            }
            at += size
        }
        let wide = flags & 0x80 != 0
        for flag in [0x04, 0x08, 0x10, 0x20, 0x40] where flags & flag != 0 { // name, relative path, folder, arguments, icon
            guard let length = file.u16(at), let text = file.slice(at + 2, length * (wide ? 2 : 1)) else { return }
            if flag == 0x40 {
                icon = String(data: text, encoding: wide ? .utf16LittleEndian : .windowsCP1252)?.trimmingCharacters(in: .controlCharacters)
            }
            at += 2 + text.count
        }
    }
}

/// Little-endian reads that return nil past the end, because these files come from anywhere.
struct Bytes {
    private let data: Data
    init(_ data: Data) { self.data = data }

    func slice(_ at: Int, _ count: Int) -> Data? {
        guard at >= 0, count >= 0, at <= data.count, count <= data.count - at else { return nil }
        let start = data.startIndex + at
        return data[start..<(start + count)]
    }
    func u16(_ at: Int) -> Int? { slice(at, 2)?.reversed().reduce(0) { $0 << 8 | Int($1) } }
    func u32(_ at: Int) -> Int? { slice(at, 4)?.reversed().reduce(0) { $0 << 8 | Int($1) } }
}
