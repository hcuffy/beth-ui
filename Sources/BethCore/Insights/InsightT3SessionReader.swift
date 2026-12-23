import Foundation
import SQLite3

struct InsightT3ReadRequest: Sendable {
    var path: String
    var since: Date
    var byteBudget: Int
    var busyTimeoutMilliseconds: Int32 = 250
}

enum InsightT3ReadOutcome: String, Codable, Equatable, Sendable {
    case read
    case busy
    case unreadable
    case timedOut
    case failed
    case cancelled
}

struct InsightT3ReadResult: Sendable {
    var sessions: [InsightParsedSession] = []
    var bytesRead = 0
    var outcome = InsightT3ReadOutcome.read
}

struct InsightT3SessionReader {
    static let maximumRows = 5000
    static let maximumTextLength = 600
    static let retryLimit = 2
    static let retryDelay: TimeInterval = 0.05

    func read(_ request: InsightT3ReadRequest) -> InsightT3ReadResult {
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI
        guard let uri = Self.readOnlyURI(for: request.path), sqlite3_open_v2(uri, &database, flags, nil) == SQLITE_OK, let database else {
            sqlite3_close(database)
            return InsightT3ReadResult(outcome: .unreadable)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, request.busyTimeoutMilliseconds)
        guard sqlite3_exec(database, "PRAGMA query_only = ON", nil, nil, nil) == SQLITE_OK else {
            return InsightT3ReadResult(outcome: .unreadable)
        }
        return Self.query(database, request: request)
    }

    static func readOnlyURI(for path: String) -> String? {
        path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).map { "file:" + $0 + "?mode=ro" }
    }

    private static func query(_ database: OpaquePointer, request: InsightT3ReadRequest) -> InsightT3ReadResult {
        let sql = """
            SELECT thread_id, created_at, substr(json_extract(payload_json, '$.text'), 1, \(maximumTextLength))
            FROM orchestration_v2_projection_messages
            WHERE role = 'user' AND created_at >= ?1
              AND json_extract(payload_json, '$.createdBy') = 'user'
              AND json_extract(payload_json, '$.notification') IS NULL
            ORDER BY created_at DESC LIMIT \(maximumRows)
            """
        var statement: OpaquePointer?
        var code = prepare(database, sql: sql, statement: &statement)
        defer { sqlite3_finalize(statement) }
        guard code == SQLITE_OK else { return InsightT3ReadResult(outcome: classify(code)) }
        let cutoff = request.since.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, cutoff, -1, transient) == SQLITE_OK else { return InsightT3ReadResult(outcome: .unreadable) }
        var result = InsightT3ReadResult()
        var byThread: [String: [InsightSessionEvent]] = [:]
        while !Task.isCancelled {
            code = step(statement, canRetry: byThread.isEmpty && result.bytesRead == 0)
            guard code == SQLITE_ROW else {
                result.outcome = code == SQLITE_DONE ? .read : classify(code)
                break
            }
            guard let row = row(statement) else { continue }
            guard result.bytesRead + row.size <= request.byteBudget else { break }
            result.bytesRead += row.size
            if let event = row.event { byThread[row.thread, default: []].append(event) }
        }
        result.sessions = byThread.keys.sorted().map { thread in
            InsightParsedSession(id: "t3-" + thread, events: (byThread[thread] ?? []).sorted { $0.date < $1.date }, tool: .t3Code)
        }
        return result
    }

    private static func prepare(_ database: OpaquePointer, sql: String, statement: inout OpaquePointer?) -> Int32 {
        var code = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        var attempt = 0
        while isContended(code), attempt < retryLimit {
            sqlite3_finalize(statement)
            statement = nil
            Thread.sleep(forTimeInterval: retryDelay)
            code = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
            attempt += 1
        }
        return code
    }

    private static func step(_ statement: OpaquePointer?, canRetry: Bool) -> Int32 {
        var code = sqlite3_step(statement)
        var attempt = 0
        while canRetry, isContended(code), attempt < retryLimit {
            sqlite3_reset(statement)
            Thread.sleep(forTimeInterval: retryDelay)
            code = sqlite3_step(statement)
            attempt += 1
        }
        return code
    }

    private static func isContended(_ code: Int32) -> Bool {
        code == SQLITE_BUSY || code == SQLITE_LOCKED
    }

    private static func classify(_ code: Int32) -> InsightT3ReadOutcome {
        isContended(code) ? .busy : .unreadable
    }

    private static func row(_ statement: OpaquePointer?) -> (thread: String, size: Int, event: InsightSessionEvent?)? {
        guard let thread = text(statement, column: 0), let stamp = text(statement, column: 1) else { return nil }
        let message = text(statement, column: 2) ?? ""
        let size = thread.utf8.count + stamp.utf8.count + message.utf8.count
        let prompt = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let date = InsightSessionDates.parse(stamp), !prompt.isEmpty, !TranscriptText.isNoise(prompt) else { return (thread, size, nil) }
        return (thread, size, InsightSessionEvent(date: date, kind: .prompt(prompt)))
    }

    private static func text(_ statement: OpaquePointer?, column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, column) else { return nil }
        return String(cString: pointer)
    }
}
