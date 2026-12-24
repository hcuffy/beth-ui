import Foundation

public enum StoredFileProblem: Error, Equatable, Sendable {
    case unreadable
    case damaged
    case newerVersion

    public func message(path: String) -> String {
        let cause =
            switch self {
            case .unreadable: "cannot read"
            case .damaged: "cannot understand"
            case .newerVersion: "is too old for"
            }
        return "Beth \(cause) \(path). It left the file as it is and saves nothing to it. Quit Beth, move or repair the file, then open Beth again."
    }
}

struct StoredFileHeader: Decodable {
    var version: Int
}

enum StoredFile {
    static func read<Document: Decodable>(_ type: Document.Type, at path: String, currentVersion: Int) throws(StoredFileProblem) -> Document? {
        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: path))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw .unreadable
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(StoredFileHeader.self, from: data) else { throw .damaged }
        guard header.version <= currentVersion else { throw .newerVersion }
        guard let document = try? decoder.decode(Document.self, from: data) else { throw .damaged }
        return document
    }
}
