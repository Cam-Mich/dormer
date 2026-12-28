import Foundation

/// Valve's nested "key" "value" text format, used by Steam's library files.
public indirect enum VDF: Equatable {
    case text(String)
    case group([String: VDF])

    public subscript(key: String) -> VDF? {
        guard case .group(let items) = self else { return nil }
        return items[key.lowercased()]
    }
    public var string: String? { if case .text(let s) = self { return s }; return nil }
    public var int: Int64? { string.flatMap { Int64($0) } }

    public static func parse(_ source: String) -> VDF {
        var tokens: [Token] = []
        var i = source.startIndex
        while i < source.endIndex {
            let c = source[i]
            if c == "{" { tokens.append(.open); i = source.index(after: i) }
            else if c == "}" { tokens.append(.close); i = source.index(after: i) }
            else if c == "\"" {
                var value = ""
                i = source.index(after: i)
                while i < source.endIndex, source[i] != "\"" {
                    if source[i] == "\\" {
                        i = source.index(after: i)
                        guard i < source.endIndex else { break }
                        switch source[i] { case "n": value.append("\n"); case "t": value.append("\t"); default: value.append(source[i]) }
                    } else { value.append(source[i]) }
                    i = source.index(after: i)
                }
                tokens.append(.text(value))
                if i < source.endIndex { i = source.index(after: i) }
            } else if c == "/", source[i...].hasPrefix("//") {
                while i < source.endIndex, !source[i].isNewline { i = source.index(after: i) }
            } else { i = source.index(after: i) }
        }
        var position = 0
        return group(tokens, &position)
    }

    private enum Token { case open, close, text(String) }

    private static func group(_ tokens: [Token], _ p: inout Int) -> VDF {
        var items: [String: VDF] = [:]
        while p < tokens.count {
            guard case .text(let key) = tokens[p] else {
                let closing: Bool
                if case .close = tokens[p] { closing = true } else { closing = false }
                p += 1
                if closing { break } else { continue }
            }
            p += 1
            guard p < tokens.count else { break }
            switch tokens[p] {
            case .text(let value): items[key.lowercased()] = .text(value); p += 1
            case .open: p += 1; items[key.lowercased()] = group(tokens, &p)
            case .close: break
            }
        }
        return .group(items)
    }
}
