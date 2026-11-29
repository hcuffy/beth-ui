import Foundation

let maximumFileLines = 250
let allowedDirectivePrefixes = ["// swift-tools-version", "// swift-format-ignore", "#!"]

enum ScanState {
    case code
    case lineComment
    case blockComment(depth: Int)
    case string(delimiter: String, hashCount: Int)
}

struct Finding {
    let path: String
    let line: Int
    let message: String
}

func isAllowedDirective(_ lineText: Substring) -> Bool {
    let trimmed = lineText.trimmingCharacters(in: .whitespaces)
    return allowedDirectivePrefixes.contains { trimmed.hasPrefix($0) }
}

func scanFile(path: String) -> [Finding] {
    guard let contents = try? String(contentsOfFile: path, encoding: .utf8) else {
        return [Finding(path: path, line: 0, message: "cannot read file")]
    }
    var findings: [Finding] = []
    let lines = contents.split(separator: "\n", omittingEmptySubsequences: false)
    if lines.count > maximumFileLines + 1 {
        findings.append(Finding(path: path, line: lines.count, message: "file has more than \(maximumFileLines) lines"))
    }
    let characters = Array(contents.unicodeScalars)
    var stateStack: [ScanState] = [.code]
    var interpolationDepths: [Int] = []
    var parenthesisDepth = 0
    var lineNumber = 1
    var index = 0

    func peek(_ offset: Int) -> Character? {
        let position = index + offset
        return position < characters.count ? Character(characters[position]) : nil
    }

    func lineText(_ number: Int) -> Substring {
        number - 1 < lines.count ? lines[number - 1] : ""
    }

    while index < characters.count {
        let character = Character(characters[index])
        if character == "\n" {
            lineNumber += 1
            if case .lineComment = stateStack.last {
                stateStack.removeLast()
            }
            index += 1
            continue
        }
        switch stateStack.last ?? .code {
        case .code:
            if character == "/" && peek(1) == "/" {
                if !isAllowedDirective(lineText(lineNumber)) {
                    findings.append(Finding(path: path, line: lineNumber, message: "line comment"))
                }
                stateStack.append(.lineComment)
                index += 2
            } else if character == "/" && peek(1) == "*" {
                findings.append(Finding(path: path, line: lineNumber, message: "block comment"))
                stateStack.append(.blockComment(depth: 1))
                index += 2
            } else if character == "#" || character == "\"" {
                var hashCount = 0
                while peek(hashCount) == "#" {
                    hashCount += 1
                }
                if peek(hashCount) == "\"" {
                    let isMultiline = peek(hashCount + 1) == "\"" && peek(hashCount + 2) == "\""
                    let delimiter = isMultiline ? "\"\"\"" : "\""
                    stateStack.append(.string(delimiter: delimiter, hashCount: hashCount))
                    index += hashCount + delimiter.count
                } else {
                    index += max(hashCount, 1)
                }
            } else if character == "(" {
                parenthesisDepth += 1
                index += 1
            } else if character == ")" {
                if let depth = interpolationDepths.last, depth == parenthesisDepth {
                    interpolationDepths.removeLast()
                    stateStack.removeLast()
                }
                parenthesisDepth -= 1
                index += 1
            } else {
                index += 1
            }
        case .lineComment:
            index += 1
        case .blockComment(let depth):
            if character == "*" && peek(1) == "/" {
                stateStack.removeLast()
                if depth > 1 {
                    stateStack.append(.blockComment(depth: depth - 1))
                }
                index += 2
            } else if character == "/" && peek(1) == "*" {
                stateStack.removeLast()
                stateStack.append(.blockComment(depth: depth + 1))
                index += 2
            } else {
                index += 1
            }
        case .string(let delimiter, let hashCount):
            let escapePrefix = "\\" + String(repeating: "#", count: hashCount)
            let remaining = String(String.UnicodeScalarView(characters[index..<min(index + 8, characters.count)]))
            if remaining.hasPrefix(escapePrefix + "(") {
                parenthesisDepth += 1
                interpolationDepths.append(parenthesisDepth)
                stateStack.append(.code)
                index += escapePrefix.count + 1
            } else if remaining.hasPrefix(escapePrefix) && hashCount == 0 {
                index += 2
            } else if remaining.hasPrefix(delimiter + String(repeating: "#", count: hashCount)) {
                stateStack.removeLast()
                index += delimiter.count + hashCount
            } else {
                index += 1
            }
        }
    }
    return findings
}

func swiftFiles(in directories: [String]) -> [String] {
    var paths: [String] = []
    let fileManager = FileManager.default
    for directory in directories {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory, isDirectory: &isDirectory) else {
            continue
        }
        if !isDirectory.boolValue {
            paths.append(directory)
            continue
        }
        let enumerator = fileManager.enumerator(atPath: directory)
        while let relativePath = enumerator?.nextObject() as? String {
            if relativePath.hasSuffix(".swift") && !relativePath.contains(".build/") {
                paths.append("\(directory)/\(relativePath)")
            }
        }
    }
    return paths.sorted()
}

let targets = CommandLine.arguments.count > 1 ? Array(CommandLine.arguments.dropFirst()) : ["Package.swift", "Sources", "Tests", "scripts"]
let allFindings = swiftFiles(in: targets).flatMap(scanFile)
for finding in allFindings {
    FileHandle.standardError.write(Data("\(finding.path):\(finding.line): \(finding.message)\n".utf8))
}
if !allFindings.isEmpty {
    FileHandle.standardError.write(Data("checkNoComments: \(allFindings.count) problem(s). Rationale goes in DECISIONS.md.\n".utf8))
    exit(1)
}
print("checkNoComments: ok")
