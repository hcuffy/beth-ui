import Foundation

struct OperationState {
    let gitDirectory: String
    var mergeAutostash: String?

    private static let mergeFiles: Set<String> = [
        "allow_rerere_autoupdate", "author-script", "autostash", "cdate_is_adate", "done", "drop_redundant_commits", "end", "git-rebase-todo",
        "git-rebase-todo.backup", "gpg_sign_opt", "head-name", "ignore_date", "interactive", "keep_redundant_commits", "message", "msgnum",
        "no-reschedule-failed-exec", "onto", "orig-head", "patch", "quiet", "reschedule-failed-exec", "rewritten-list", "rewritten-pending",
        "signoff", "stopped-sha", "verbose",
    ]
    private static let applyFiles: Set<String> = [
        "abort-safety", "allow_rerere_autoupdate", "apply-opt", "author-script", "autostash", "committer-date-is-author-date", "final-commit",
        "gpg_sign_opt", "head-name", "ignore-date", "info", "keep", "keepcr", "last", "messageid", "msg-clean", "next", "onto", "orig-head",
        "original-commit", "patch", "patch-merge-index", "quiet", "quoted-cr", "rebasing", "rewritten", "scissors", "sign", "signoff",
        "threeway", "utf8", "verbose",
    ]
    private static let sequencerFiles: Set<String> = ["abort-safety", "head", "opts", "todo"]
    private static let sequencerOptions: Set<String> = [
        "allow-empty", "allow-empty-message", "allow-ff", "allow-rerere-auto", "default-msg-cleanup", "drop-redundant-commits", "edit",
        "gpg-sign", "keep-redundant-commits", "no-commit", "record-origin", "signoff",
    ]
    private static let idleCommands: Set<Substring> = ["drop", "d", "noop"]
    private static let autostashFiles = ["rebase-merge/autostash", "rebase-apply/autostash"]

    func continuationRevisions() throws(GitRefusal) -> [String] {
        var revisions = try autostashRevisions()
        if let names = try files(in: "rebase-merge", allowed: Self.mergeFiles), names.contains("git-rebase-todo") {
            revisions += try todoRevisions("rebase-merge/git-rebase-todo", isSequencer: false)
        }
        if let names = try files(in: "rebase-apply", allowed: Self.applyFiles.union(Self.patchNames(in: path("rebase-apply")))) {
            revisions += try applyRevisions(names)
        }
        if let names = try files(in: "sequencer", allowed: Self.sequencerFiles) {
            if names.contains("opts") { try checkOptions() }
            if names.contains("todo") { revisions += try todoRevisions("sequencer/todo", isSequencer: true) }
        }
        return revisions
    }

    func autostashRevisions() throws(GitRefusal) -> [String] {
        var revisions = try mergeAutostash.map { stash throws(GitRefusal) in Self.stashRevisions(try revision(stash, in: "MERGE_AUTOSTASH")) } ?? []
        for name in Self.autostashFiles where FileManager.default.fileExists(atPath: path(name)) {
            let stash = try revision(try text(name).trimmingCharacters(in: .whitespacesAndNewlines), in: name)
            revisions += Self.stashRevisions(stash)
        }
        return revisions
    }

    private static func stashRevisions(_ stash: String) -> [String] { [stash, stash + "^2", stash + "^3"] }

    private func path(_ name: String) -> String { gitDirectory + "/" + name }

    private static func refusal(_ reason: String) -> GitRefusal { GitRefusal(message: reason) }

    private static func patchNames(in directory: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
        return names.filter { $0.wholeMatch(of: #/[0-9]{4,}/#) != nil }
    }

    private static func type(of path: String) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
    }

    private func files(in directory: String, allowed: Set<String>) throws(GitRefusal) -> [String]? {
        guard let type = Self.type(of: path(directory)) else { return nil }
        guard type == .typeDirectory, let names = try? FileManager.default.contentsOfDirectory(atPath: path(directory)) else {
            throw Self.refusal("\(directory) cannot be read")
        }
        for name in names {
            let file = path(directory + "/" + name)
            guard allowed.contains(name), Self.type(of: file) == .typeRegular, FileManager.default.isReadableFile(atPath: file) else {
                throw Self.refusal("\(directory)/\(name) is not a file Beth knows")
            }
        }
        return names.sorted()
    }

    private func text(_ name: String) throws(GitRefusal) -> String {
        guard let data = FileManager.default.contents(atPath: path(name)) else { throw Self.refusal("\(name) cannot be read") }
        return String(decoding: data, as: UTF8.self)
    }

    private func revision(_ text: String, in name: String) throws(GitRefusal) -> String {
        guard text.wholeMatch(of: #/[0-9a-f]{4,64}/#) != nil else { throw Self.refusal("\(name) does not name a commit") }
        return text
    }

    private func todoRevisions(_ name: String, isSequencer: Bool) throws(GitRefusal) -> [String] {
        var revisions: [String] = []
        for line in try text(name).split(whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let command = words.first, !command.hasPrefix("#"), !Self.idleCommands.contains(command) else { continue }
            let isPick = command == "pick" || command == "p"
            let isRevert = isSequencer && command == "revert"
            guard isPick || isRevert, words.count > 1 else { throw Self.refusal("\(name) has the step \"\(command)\"") }
            let commit = try revision(String(words[1]), in: name)
            revisions += isRevert ? [commit, commit + "^"] : [commit]
        }
        return revisions
    }

    private func applyRevisions(_ names: [String]) throws(GitRefusal) -> [String] {
        guard names.contains("rebasing"), !names.contains("applying") else { throw Self.refusal("rebase-apply is not a rebase") }
        if names.contains("apply-opt"), !(try text("rebase-apply/apply-opt")).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw Self.refusal("rebase-apply/apply-opt adds options")
        }
        var revisions: [String] = []
        for name in names where name.wholeMatch(of: #/[0-9]{4,}/#) != nil {
            let patch = try text("rebase-apply/" + name)
            guard let header = patch.prefixMatch(of: #/From ([0-9a-f]{40,64}) /#) else { throw Self.refusal("rebase-apply/\(name) is not a commit") }
            revisions.append(String(header.1))
        }
        return revisions
    }

    private func checkOptions() throws(GitRefusal) {
        for line in try text("sequencer/opts").split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed == "[options]" { continue }
            let key = trimmed.prefix { $0 != "=" }.trimmingCharacters(in: .whitespaces).lowercased()
            guard Self.sequencerOptions.contains(key) else { throw Self.refusal("sequencer/opts sets \"\(key)\"") }
        }
    }
}
