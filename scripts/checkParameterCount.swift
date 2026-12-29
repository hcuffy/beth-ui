import Foundation

let maximumParameters = 3
let systemRequirementNames: Set<String> = ["urlSession", "sizeThatFits", "placeSubviews"]
let declaration = try NSRegularExpression(pattern: #"\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?=[<(])"#)

func parameterCount(in text: [Character], from start: Int) -> Int? {
    var index = start
    var angleDepth = 0
    while index < text.count, text[index] != "(" {
        if text[index] == "<" { angleDepth += 1 }
        if text[index] == ">" { angleDepth -= 1 }
        if text[index] == "\n", angleDepth <= 0 { return nil }
        index += 1
    }
    guard index < text.count else { return nil }
    var depth = 0
    var commas = 0
    var hasContent = false
    var isInString = false
    while index < text.count {
        let character = text[index]
        if isInString {
            if character == "\\" { index += 1 } else if character == "\"" { isInString = false }
        } else if character == "\"" {
            isInString = true
        } else if "([{".contains(character) {
            depth += 1
            if depth > 1 { hasContent = true }
        } else if ")]}".contains(character) {
            depth -= 1
            if depth == 0 { return hasContent ? commas + 1 : 0 }
        } else if character == "<", depth >= 1 {
            depth += 1
            hasContent = true
        } else if character == ">", depth >= 2, index > 0, text[index - 1] != "-" {
            depth -= 1
        } else if character == ",", depth == 1 {
            commas += 1
        } else if !character.isWhitespace, depth == 1 {
            hasContent = true
        }
        index += 1
    }
    return nil
}

func swiftFiles(under root: String) -> [String] {
    guard let walker = FileManager.default.enumerator(atPath: root) else { return [] }
    return walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.map { root + "/" + $0 }.sorted()
}

var failures = 0
for path in CommandLine.arguments.dropFirst().flatMap(swiftFiles) {
    guard let contents = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
    let text = Array(contents)
    let range = NSRange(contents.startIndex..., in: contents)
    for match in declaration.matches(in: contents, range: range) {
        guard let matchRange = Range(match.range, in: contents) else { continue }
        if let nameRange = Range(match.range(at: 1), in: contents), systemRequirementNames.contains(String(contents[nameRange])) { continue }
        let offset = contents.distance(from: contents.startIndex, to: matchRange.upperBound)
        guard let count = parameterCount(in: text, from: offset), count > maximumParameters else { continue }
        let line = text[0..<offset].filter { $0 == "\n" }.count + 1
        print("\(path):\(line): function has \(count) parameters, at most \(maximumParameters) are allowed")
        failures += 1
    }
}
if failures > 0 { exit(1) }
print("Parameter count check passed.")
