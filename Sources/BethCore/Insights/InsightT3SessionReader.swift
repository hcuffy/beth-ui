import Foundation
import SQLite3

struct InsightT3SessionReader {
    static let maximumRows = 5000
    static let maximumTextLength = 600

    func sessions(databasePath: String, since: Date) -> [InsightParsedSession] {
        var database: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let database else {
            sqlite3_close(database)
            return []
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 200)
        let cutoff = since.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        let query = """
            SELECT thread_id, created_at, substr(json_extract(payload_json, '$.text'), 1, \(Self.maximumTextLength))
            FROM orchestration_v2_projection_messages
            WHERE role = 'user' AND created_at >= '\(cutoff)'
              AND json_extract(payload_json, '$.createdBy') = 'user'
              AND json_extract(payload_json, '$.notification') IS NULL
            ORDER BY created_at DESC LIMIT \(Self.maximumRows)
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(statement) }
        var byThread: [String: [InsightSessionEvent]] = [:]
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let thread = Self.text(statement, column: 0), let stamp = Self.text(statement, column: 1),
                let date = InsightSessionDates.parse(stamp), let message = Self.text(statement, column: 2)
            else { continue }
            let prompt = message.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !prompt.isEmpty else { continue }
            byThread[thread, default: []].append(InsightSessionEvent(date: date, kind: .prompt(prompt)))
        }
        return byThread.keys.sorted().map { thread in
            InsightParsedSession(id: "t3-" + thread, events: (byThread[thread] ?? []).sorted { $0.date < $1.date }, tool: .t3Code)
        }
    }

    private static func text(_ statement: OpaquePointer?, column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, column) else { return nil }
        return String(cString: pointer)
    }
}
