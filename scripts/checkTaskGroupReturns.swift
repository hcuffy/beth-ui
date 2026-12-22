import Foundation

enum BlockKind {
    case child
    case doCatch
    case other
}

struct Violation {
    var line: Int
}

let childStarters: Set<String> = ["addTask", "addTaskUnlessCancelled", "addImmediateTask", "addImmediateTaskUnlessCancelled"]

struct Scanner {
    let text: [Character]
    var index = 0
    var line = 1
    var stack: [BlockKind] = []
    var pending: BlockKind?
    var armedParenDepth: Int?
    var parenDepth = 0
    var violations: [Violation] = []

    init(_ contents: String) {
        text = Array(contents)
    }

    func character(at position: Int) -> Character? {
        position < text.count ? text[position] : nil
    }

    func nextSignificant(from position: Int) -> Character? {
        var position = position
        while let character = character(at: position), character.isWhitespace { position += 1 }
        return character(at: position)
    }

    func previousSignificant(before position: Int) -> Character? {
        var position = position - 1
        while position >= 0, text[position].isWhitespace { position -= 1 }
        return position >= 0 ? text[position] : nil
    }

    mutating func advance() {
        if character(at: index) == "\n" { line += 1 }
        index += 1
    }

    mutating func skip(until terminator: String) {
        let pattern = Array(terminator)
        while index < text.count {
            if Array(text[index..<min(index + pattern.count, text.count)]) == pattern {
                for _ in pattern { advance() }
                return
            }
            if text[index] == "\\", pattern.first == "\"" {
                advance()
            }
            advance()
        }
    }

    mutating func skipStringOrComment() -> Bool {
        let current = text[index]
        let next = character(at: index + 1)
        if current == "/", next == "/" {
            while index < text.count, text[index] != "\n" { advance() }
            return true
        }
        if current == "/", next == "*" {
            skip(until: "*/")
            return true
        }
        guard current == "\"" || current == "#" else { return false }
        var hashes = 0
        var position = index
        while character(at: position) == "#" {
            hashes += 1
            position += 1
        }
        guard character(at: position) == "\"" else { return false }
        let isMultiline = character(at: position + 1) == "\"" && character(at: position + 2) == "\""
        let quote = isMultiline ? "\"\"\"" : "\""
        while index < position + quote.count { advance() }
        let closing = quote + String(repeating: "#", count: hashes)
        if hashes > 0 {
            skipRaw(until: closing)
        } else {
            skip(until: closing)
        }
        return true
    }

    mutating func skipRaw(until terminator: String) {
        let pattern = Array(terminator)
        while index < text.count {
            if Array(text[index..<min(index + pattern.count, text.count)]) == pattern {
                for _ in pattern { advance() }
                return
            }
            advance()
        }
    }

    mutating func readIdentifier() -> String {
        let start = index
        while let character = character(at: index), character.isLetter || character.isNumber || character == "_" { advance() }
        return String(text[start..<index])
    }

    mutating func handle(identifier: String, start: Int) {
        if identifier == "do" || identifier == "catch" {
            pending = .doCatch
            return
        }
        if childStarters.contains(identifier), previousSignificant(before: start) == ".",
            let next = nextSignificant(from: index), next == "(" || next == "{"
        {
            armedParenDepth = parenDepth
            return
        }
        guard identifier == "return", let child = stack.lastIndex(of: .child) else { return }
        if stack[(child + 1)...].contains(.doCatch) { violations.append(Violation(line: line)) }
    }

    mutating func handle(punctuation character: Character) {
        switch character {
        case "(":
            parenDepth += 1
        case ")":
            parenDepth -= 1
            if let armed = armedParenDepth, parenDepth == armed, nextSignificant(from: index + 1) != "{" { armedParenDepth = nil }
        case "{":
            if armedParenDepth != nil {
                stack.append(.child)
                armedParenDepth = nil
            } else {
                stack.append(pending ?? .other)
            }
            pending = nil
        case "}":
            if !stack.isEmpty { stack.removeLast() }
        default:
            break
        }
    }

    mutating func scan() -> [Violation] {
        while index < text.count {
            if skipStringOrComment() { continue }
            let current = text[index]
            if current.isLetter || current == "_" {
                let start = index
                let identifier = readIdentifier()
                handle(identifier: identifier, start: start)
                continue
            }
            handle(punctuation: current)
            advance()
        }
        return violations
    }
}

func swiftFiles(under root: String) -> [String] {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: root, isDirectory: &isDirectory) else { return [] }
    guard isDirectory.boolValue else { return [root] }
    guard let walker = FileManager.default.enumerator(atPath: root) else { return [] }
    return walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.map { root + "/" + $0 }.sorted()
}

var failures = 0
for path in CommandLine.arguments.dropFirst().flatMap(swiftFiles) {
    guard let contents = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
    var scanner = Scanner(contents)
    for violation in scanner.scan() {
        print(
            "\(path):\(violation.line): return inside do/catch in a task group child closure. "
                + "Assign the result in the do/catch and return once after it (DECISIONS.md B101/B102).")
        failures += 1
    }
}
if failures > 0 { exit(1) }
print("Task group return check passed.")
