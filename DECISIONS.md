# Decisions

## B1: Native Swift and SwiftUI

Beth lives in the menu bar all day and uses the menu bar, notifications, Keychain, launch at login, global hotkeys and the macOS 26 look. Swift calls these directly, keeps the app small and needs one language. Electron and Tauri were rejected for size, extra layers and two languages.

## B2: Swift Package Manager, no Xcode project

No project generator is installed and a hand-written `.xcodeproj` is hard to review. `scripts/buildApp.sh` assembles `Beth.app` from the SwiftPM binary and `Resources/Info.plist`.

## B3: Menu bar agent app

`LSUIElement` is true, so Beth has no Dock icon by default. The menu bar panel is the quick view; the main window opens from it.

## B4: Ad-hoc signing for local builds

Local builds are signed ad-hoc (`codesign --sign -`) so notifications and Keychain work. Public releases need a Developer ID signature and notarization, set with `SIGNING_IDENTITY`.

## B5: Install to `~/Applications`

`make install` copies to `~/Applications` so no admin password is needed. `INSTALL_DIRECTORY=/Applications` overrides it.

## B6: Secrets only in the Keychain

Service tokens are stored as generic passwords under the service `io.github.hcuffy.beth`, one account per integration. Nothing secret goes to `UserDefaults`, files or logs.

## B7: No code comments

Same rule as the author's other public repos: code explains itself through names, and reasons live here. `scripts/checkNoComments.swift` enforces it and the 250-line file limit.

## B8: Model routing

Opus 5.5 plans and delegates, Sonnet 5.5 codes and writes, Haiku 5.5 does bulk jobs, Fable 5.2 only on escalation. This is our own split based on how Anthropic describes the models, not an Anthropic recommendation.

## B10: Original app icon drawn in code

The icon is an original mark: a bright point sending signal arcs to both sides (blue working, amber waiting, green done) under a colour band, on a dark glass tile. It does not copy any existing character or franchise artwork, because the app is public. `scripts/makeIcon.swift` draws it with Core Graphics at every size and `scripts/makeIcon.sh` packs `Resources/AppIcon.icns`, so the icon is reviewable as code and needs no design tool. Sizes of 32 px and below use a simplified mark.

## B9: SwiftTerm for the built-in terminal

Beth's terminal drawer needs a real terminal emulator (pseudo-terminal, escape sequences, colours, selection) to run a login shell and Claude Code. Writing one is out of scope. SwiftTerm is a maintained Swift terminal emulator whose `LocalProcessTerminalView` wraps an AppKit view and a local process, so it fits `NSViewRepresentable` directly. It is the only added dependency. Pinned to `1.99.4` with `.exact`: the newer 1.99.5 and 1.99.6 are younger than the 14-day rule in CONTRIBUTING.md, so the newest release older than 14 days is used. Raise the pin once a newer release is at least 14 days old.

## B11: Git safety config and trust approval

Beth runs git on every repository in the projects folder without asking, and a repository's own config can make git run commands (`core.fsmonitor`, `filter.<name>.clean` and `.process` together with `.gitattributes`, includes that pull those in). Every git call is built by `GitInvocation`: `-c core.fsmonitor=false -c core.hooksPath=/dev/null -c core.pager=cat --no-optional-locks`, plus `GIT_OPTIONAL_LOCKS=0`, `GIT_TERMINAL_PROMPT=0` and `LC_ALL=C`. The system and global config stay active (`GIT_CONFIG_NOSYSTEM` is not set) because the user's own filters, such as Git LFS, are legitimate. Filters cannot be switched off with one flag, so before `git status` Beth runs one `git config --show-scope --get-regexp` with `GitInvocation.configProbePattern`, which executes nothing. The pattern covers every key through which a repository can make git run a program or redirect it: `filter.*`, `include*`, `core.fsmonitor|hookspath|sshcommand|gitproxy|editor|pager|askpass`, `sequence.editor`, `credential.*`, `diff.external`, `diff.*.command|textconv`, `merge.*.driver`, `gpg.program`, `gpg.*.program`, `uploadpack.*`, `remote.*.uploadpack|receivepack|vcs`, `protocol.*.allow`, `url.*.insteadof|pushinsteadof` and `http.*proxy`. If any matching line has scope `local` or `worktree` (this covers `.git/config`, `config.worktree` with `extensions.worktreeConfig`, linked worktrees and `.git` files pointing to another git directory), `status` and `worktree list` are skipped: the repository gets `trust: .needsApproval` and shows branches only (`for-each-ref` runs no filters). Global and system lines are ignored so Git LFS keeps working. The fingerprint covers all matched local and worktree lines, so a changed value invalidates an approval. `status` runs with `--ignore-submodules=all`, so submodule configs are never used; submodule configs are not probed. Approval stores the normalized path together with a SHA-256 fingerprint of the local and worktree probe lines (values included) under `approvedRepositories`. The probe runs on every scan, so a config that changes after approval needs approval again, and approved repositories show a "Revoke approval" button. Verified against hostile repositories (worktree config, worktree include, linked worktree, gitdir file, submodule, fsmonitor): no payload ran.

## B12: Non-blocking command runner and one shared limiter

The first runner blocked three GCD threads per git process (`waitUntilExit` and two `readDataToEndOfFile` readers behind a `DispatchGroup.wait()` with no timeout). With about 64 concurrent processes the global pool was exhausted and everything hung. `ProcessCommandRunner` now blocks no thread: output arrives through `readabilityHandler`, exit through `terminationHandler`, and one checked continuation is resumed exactly once. The 10 s timeout is a `Task` that resumes with `timedOut`, closes Beth's read ends (so a grandchild that keeps a pipe open cannot hold the call), sends SIGTERM and then SIGKILL after 1 s. After a normal exit the runner waits at most 1 s for the pipes to reach end of file and returns what it has. Task cancellation terminates the process. Starting, the cancelled/finished check and `process.run()` happen under one lock, so a cancel that arrives first never launches the process and one that arrives later always terminates it (verified: 2000 racing runs left no orphan processes). A single actor semaphore (`AsyncSemaphore.git`, limit 8) wraps every git call in `GitRepositoryReader`, including single-repository rescans, so the number of git processes is bounded no matter how many scans and file events overlap.

## B13: No typed commands in terminal tabs

Sending `command + "\r"` into a live shell lets control characters in the text (for example Ctrl-C) break out of the quoting. A tab that needs a command now starts the shell with `-l -i -c '<fixed script>' beth <arguments>`; the script is a constant (`claude --model "$1"; exec "$SHELL" -l`, so the tab stays usable after Claude exits) and the values are passed as argv, never interpolated. Model IDs must use only ASCII letters, digits and `._:[]-` and must not start with `-` (`ClaudeModel.isValidIdentifier`); otherwise the launch is refused with a message and the Settings custom field shows an invalid state and does not save the value. The script runs under the user's `$SHELL` only when it is sh, bash, zsh, ksh or dash; other shells (fish, nushell) get `/bin/zsh`, and the script still ends in the user's own shell. `ControlCharacterSanitizer` strips C0 and C1 controls and DEL except tab and newline; tab titles pass through it and are capped at 80 characters. The old typed-command path is removed.

## B14: OSC 52 clipboard policy

SwiftTerm 1.99.2 answers an OSC 52 read request with the contents of the system clipboard and lets terminal output overwrite the clipboard. The view's own `clipboardRead` and `clipboardCopy` are not overridable, but the view calls them through its public `terminalDelegate`. `TerminalClipboardGuard` is installed as that delegate: it forwards every other callback to the original view and returns nothing for clipboard reads and drops clipboard writes. Kitty clipboard (OSC 5522) stays disabled by reporting no capabilities. Copying with the mouse selection and pasting with the keyboard are unaffected. Scrollback is set to 10000 lines through `TerminalOptions`.

## B15: Hardened runtime on every build

`scripts/buildApp.sh` signs ad-hoc builds with `--options runtime`, as release builds already were, so local builds run under the same runtime restrictions as shipped ones. Spawning shells needs no entitlement under the hardened runtime, so there is no entitlements file. Release notarization steps are in the README.

## B16: Projects folder is applied by the store

The folder text field no longer drives scans per keystroke. `ProjectsStore` owns the typed value and applies it on submit, on "Choose…" or after a 600 ms pause (the pause only applies a path that exists and is a folder), so it works with the main window closed. A new folder cancels the running scan and starts a new one. `/` and the home folder itself are refused with an inline message and are never scanned or watched. Rescans are coalesced per repository (one in flight, one more if an event arrived meanwhile) and every result carries a start-order token, so a slower older scan cannot overwrite newer data. File watching uses directory-level FSEvents (no per-file events), filters on a background queue and only reports the affected repository paths to the main actor; repositories whose `.git` is a file are matched through their resolved git directory.

## B17: Hook script stores no prompt text

The Claude Code hook payload contains the user's prompt and tool data. `hook.sh` (in `~/Library/Application Support/Beth`, mode 0700 in a 0700 folder) reads the payload from stdin and extracts only `hook_event_name`, `session_id`, `notification_type` and `transcript_path` with `/usr/bin/plutil -extract <key> raw`, which ships with macOS and needs no `jq`. Control characters, including tabs and newlines, are stripped from each field, so a value cannot add a column or a line. One `printf` appends `epoch<TAB>event<TAB>sessionId<TAB>notificationType<TAB>transcriptPath` to `events.tsv` (created 0600 through `umask 077`), and the script always exits 0 so a Beth problem never blocks Claude Code. TSV was chosen over JSON lines because it needs no JSON encoder in shell and a field cannot carry an unescaped quote. Beth rejects lines whose session id is not a UUID, reads only the bytes added since its last read, keeps the reduced state in memory and rotates the file to `events.1.tsv` above 1 MB. The `notification_type` values `permission_prompt` and `idle_prompt` are taken from Claude Code's hook documentation; any other value counts as "waiting for a reply", except `auth_success`, which changes nothing. This could not be confirmed against a running Claude Code in this phase.

## B18: settings.json merge, backup and consent

Installing hooks edits `<config>/settings.json` in every Claude config folder, which is outside Beth's own folders. `HooksSettingsPlanner` is pure JSON in, JSON out: it adds one group per event (`SessionStart`, `UserPromptSubmit`, `PostToolUse` with matcher `*`, `Notification`, `Stop`, `SessionEnd`) running the quoted `hook.sh` path with a 5 s timeout, keeps every other key and every existing hook, does nothing when its command is already present, and removes only its own entries (dropping groups, events and `hooks` that become empty). Keys are written sorted, so a first install may reorder keys; the diff compares the normalized before and after text, so the reordering is not shown as a change. A settings file that is invalid JSON or has an unexpected shape is reported as unreadable and never touched. The Settings sheet shows the diff and the backup path and asks first. Applying copies the file to `settings.json.beth-backup-<yyyyMMdd-HHmmss>` (with a counter if that name exists), refuses to write if the file changed since the preview, writes atomically and restores the original file permissions. A missing file starts from `{}`. If `settings.json` is a symbolic link (for example from a dotfiles repository), Beth resolves it and writes to the real target, so the link survives: the preview says "settings.json → <real path>" and the backup sits next to the real target. The target must be a regular file inside the user's home folder; anything else (outside home, a directory, a dangling link) is refused with an explanation, and applying re-resolves the link and refuses if it now points elsewhere.

## B19: Status merge priority

A session is live when a running `claude` process is matched to it (process fallback), a herdr agent is matched to it, or its latest hook event is newer than its `SessionEnd`. A hook-only session stops being live once the process scan has completed, does not list it and its last hook event is older than 120 s, so a crashed Claude Code without a `SessionEnd` does not stay live forever. A `SessionEnd` newer than the transcript removes the session from the live list. Status priority: the latest hook event, unless the transcript was written more than 5 s after it (the hook is then stale, for example after Esc, which fires no `Stop`); then herdr; then a heuristic (transcript written under 15 s ago means working, last entry an assistant text-only reply means waiting for a reply, anything else idle). Hooks win because they are events, not guesses. The 5 s window covers the delay between a hook firing and Claude Code flushing the transcript. A herdr agent is matched to the newest session with the same folder, preferring sessions already known to be open. Process detection works like common transcript picker scripts: `--resume` names a session, other processes claim the newest sessions in their folder and config folder written after they started.

## B20: Incremental transcript parsing and no transcript text on disk

Active transcripts grow to many MB. `SessionIndexer` keeps, per file in memory only, the inode, the byte offset after the last complete line and the parser state. A file that only grew is parsed from the stored offset (a partial last line waits for its newline); a different inode or a smaller file is parsed again in full. Files unchanged in size are not read at all. Lines are first filtered by a cheap byte search for the entry types Beth reads before they are decoded. Only files modified in the last 30 days are indexed. Unlike such scripts, Beth saves no index, archive or copy: titles, branches and the last assistant message (cut to about 400 characters) live in memory and are rebuilt from the transcripts at start, so no conversation text outlives Claude Code's own cleanup. Parsing runs inside an actor off the main thread and skips malformed lines.

## B21: Menu bar icon severity colour

The menu bar icon shows how urgently the user must act through colour, in four levels: green (nothing needs the user), yellow (a session is done and not yet seen), orange (a session waits for a reply), red (a session needs permission). The most severe level present wins. Within a level the colour gets more saturated and brighter as more sessions are at that level: one session is muted, three or more are fully vivid. Red starts at 0.8 of full intensity, so it is always the most vivid. `MenuBarSeverity` in BethCore computes level, intensity (0 to 1) and the VoiceOver label (for example "Beth: 2 need permission") from the status counts and is unit tested. Template images cannot hold colour, so the icon is a non-template `NSImage` drawn with a drawing handler, which runs again for the current appearance. It repeats the app icon in small form and in its colours, so it reads as Beth and not as a signal glyph: an amber arc on the left, a green one on the right, and the blue to amber to green sweep on top. The app icon's blue inner arcs are left out so the centre point can be large enough (6.8 pt) to tell yellow from orange at a glance. Only the centre point changes: it carries the severity colour with a soft glow and a small white highlight. Colour is the only visual cue for the state at 18 pt; the VoiceOver label and the menu bar panel's summary line carry the state in words. The colours stay vivid on light and dark menu bars, so the icon does not follow the menu bar ink colour. With "Increase contrast" on, the centre is fully saturated and the arcs are thicker.

## B22: Custom accounts, secret split and a minimal MCP handshake tester

Settings → Accounts has a "Custom" section for two kinds of entry that Beth only stores for now: a custom service (base URL, bearer or custom-header auth, token) and a custom MCP server (stdio command with arguments and environment, or Streamable HTTP URL with headers). The non-secret configuration is `~/Library/Application Support/Beth/custom-accounts.json` (folder 0700, file 0600): `CustomAccountsStorage` writes a 0600 temporary file and renames it over the old one, so the file is never visible with wider permissions and a crash leaves the old file intact. The document has a `version` (1); a file that cannot be read or has a newer version is left untouched, shown as an error and blocks saving, so Beth never overwrites data it does not understand. Secrets never enter this file, UserDefaults, logs or tests: a service token is a Keychain item `custom.<uuid>.token`, and an env or header value marked secret is a Keychain item `custom.<uuid>.env.<name>` or `custom.<uuid>.header.<name>`; the JSON holds only the reference (`secret(reference:)`). To allow this, `SecretStore` is now keyed by a plain account string and the `Integration` methods are thin wrappers. Editing keeps a secret when its field is left empty, and a secret that is removed or turned into a plain value is deleted from the Keychain on save. Removing an entry, after a confirm, deletes all its Keychain items first and the entry second. URLs must be https; http is only accepted for `localhost`, `127.0.0.1` and `::1`, and URLs with embedded credentials are refused. Header names must be RFC 7230 tokens.

"Test connection" for a service sends one GET with the auth header through an ephemeral `URLSession` with no cookies, no cache, a 10 s timeout and a delegate that follows a redirect only to the same host and never from https to http, so the token cannot be sent to another host. The MCP "Test" runs a minimal JSON-RPC 2.0 handshake written for this purpose (`initialize` with protocol version 2025-06-18, `notifications/initialized`, `tools/list`) and shows the server name, version, tool count and the first tool names, or the error and the last 20 lines of stderr. Stdio servers are started with `Process` and argv directly, never a shell; the command is resolved on `PATH` plus the usual Homebrew folders, the command is confirmed once and the approval is kept across app launches, because asking again after every launch kept the TMetric timer and MCP widgets stopped until the user confirmed the same command again. `confirmed-commands.json` in Beth's Application Support folder (0600, written through a temporary file and rename) holds SHA-256 hashes of a canonical encoding of the command, the arguments and the environment entries sorted by name, with Keychain references instead of secret values, so a changed command, argument, variable or reference asks again, while a new value stored under the same reference does not. The hashes are unkeyed, so another process running as the same local user can write approvals. A file that cannot be read approves nothing. The prompt shows the command line and the environment variable names (values are not shown and secret arguments appear masked, see B30), requests are newline-delimited JSON on stdin and stdout, total output is capped at 1 MB, and after 15 s the process gets SIGTERM and then SIGKILL after 1 s. HTTP posts with `Accept: application/json, text/event-stream`, reads a JSON body or the first SSE event that carries the matching id, and carries `Mcp-Session-Id` (and `MCP-Protocol-Version`) to later requests. No SDK is used yet because Phase 6 has not chosen the MCP client (the SDK's current version and OAuth support still have to be verified, see docs/PLAN.md), and this check needs about 300 lines, no new dependency and no commitment. It stays behind `McpConnectionTester` and is a connection test only; Phase 6 may replace it.

## B23: Git quick actions run the user's git, but only on trusted or approved repositories

Pull (`--ff-only` and `--rebase`), push, stash, reset and continue/abort are write actions the user starts on purpose. They are allowed only when the repository is `trusted` or `approved`; for `needsApproval` repositories they are disabled with a hint to approve first (`GitActionService.refusal`, also checked again when an action runs). For those repositories the actions run git without the scan's `core.hooksPath=/dev/null`, so the user's own hooks (pre-push, post-merge, ...) and config apply, as they would in a terminal, but always with `-c core.fsmonitor=false` (git runs `status` inside pull and stash, and an approved repository's fsmonitor command is exactly what a later config edit would abuse; approval is a one-time decision, not a licence for every future value). `GIT_EDITOR=true` and `GIT_SEQUENCE_EDITOR=true` are set for every write action, so a repository `core.editor` or `sequence.editor` never starts. The hardened flags stay on every scan and every read-only query (`GitRepositoryQueries`: log, stash list, ls-files, diff names, cat-file, show), because those also run on repositories that are not approved yet. Nothing can wait for input: `GIT_TERMINAL_PROMPT=0`, `GCM_INTERACTIVE=never`, `GIT_EDITOR=true` and `GIT_MERGE_AUTOEDIT=no` are always set, and `GIT_SSH_COMMAND` is `ssh -o BatchMode=yes` unless the environment already has one (then it is kept as is). An authentication failure (matched on git's wording) shows the hint "Run it in a Beth terminal to enter credentials" with a button that opens a terminal tab in the repository. Network actions time out after 120 s, others after 30 s; the existing `ProcessCommandRunner` is used with argv only, never a shell. Branch names (`GitRefValidator.isValidBranchName`, following `git check-ref-format`, never starting with `-`), commit hashes and reset targets (hash or `HEAD~n`) are validated before they reach argv, and `reset` and the log range use `--end-of-options`. There is no force push. Push and Push to origin refuse when the branch is in the protected list (Settings → General, default `main`, `master`, `trunk`, `develop`) or is the target of `refs/remotes/origin/HEAD`; the current branch and, for a plain push, the upstream branch name are both checked, and the message is "Pushing to <branch> is blocked in Beth. Open a pull request instead." It is checked when the push sheet opens and again in `GitActionService.perform`. The list is a guard against mistakes, not a security boundary: the user can still push in a terminal. The actions do not take an `AsyncSemaphore.git` permit: only one action runs at a time (the UI disables the rest), and a 120 s network call would hold one of the 8 shared permits.

Merge, rebase, cherry-pick and revert in progress are detected from the git directory (`MERGE_HEAD`, `rebase-merge`, `rebase-apply` without `applying`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`); the git directory is resolved through the `.git` file, so linked worktrees work.

## B24: Conflict resolver

The three-way merge is written in BethCore without a dependency: a line-based Myers diff (common prefix and suffix are trimmed first; the edit trace is kept as `Int32` slices; above an edit distance of 3000 the middle is treated as fully replaced instead of using quadratic memory) and a diff3 that walks the base lines that both diffs keep. Edits to neighbouring base lines are one conflict, as in git. The chunks are `unchanged`, `oursOnly`, `theirsOnly`, `bothSame` and `conflict`. `MergeSession` holds the per-chunk resolutions, per-chunk manual edits and one undo stack of snapshots; edits to the same chunk collapse into one undo step. Manual edits are stored per chunk, not as a diff of the whole text, so a later resolution can never discard an edit in another chunk. Long unchanged runs are split into 40-line chunks so the lazy rows stay small. The result keeps the line ending of the input (CRLF if most lines use it) and the trailing newline (merged three-way, so a one-sided change of it is kept). Stages come from `git show :1:`, `:2:`, `:3:`; a missing stage 1 is an empty base, delete/modify conflicts offer keep or delete, binary files (NUL in the first 8 KB) and files above 2 MB offer only whole-file ours or theirs through `git checkout --ours|--theirs`. Left is always stage 2, so in a rebase left is the upstream and right is the user's commit, and the labels say so (`ConflictLabels`). Apply writes the file and runs `git add -- <path>`. `safeUrl` resolves symlinks of the parent directory and of the file and requires the result to stay inside the resolved repository root (and outside `.git`), so a symlinked directory cannot redirect the write. Before writing, the current working-tree file with its markers is copied to `~/Library/Application Support/Beth/backups/<sha256 of repository path>/<yyyyMMdd-HHmmss>/<relative path>` (directories 0700, files 0600, last 20 per repository kept); a failed backup stops the apply. A confirm names the file and the backup folder and has a "Don't ask again for this file in this session" toggle, kept per resolver window; Continue uses `GIT_EDITOR=true`. Known limits: text is read as UTF-8 (invalid bytes are replaced), and "×" on either side means "ignore", which keeps the base text.

## B25: AI resolve uses the Claude Code CLI, proposals only

"AI resolve" runs the user's own Claude Code (`claude -p --model <coding model> --output-format json`) with the prompt on stdin, so no API key is stored or needed and the user's existing login and plan are used. The coding model is the Worker role from Settings → Models (default `claude-sonnet-5-5`), checked with `ClaudeModel.isValidIdentifier`. The call is made safe for a data-only job: `--tools ""` (no built-in tools), `--strict-mcp-config` (no MCP servers), `--disable-slash-commands`, `--no-session-persistence` (no transcript, so the session list is not polluted) and `--settings '{"disableAllHooks":true}'` (Beth's own hooks and the user's hooks do not fire). It runs in a fresh empty temporary folder, with a 120 s timeout, through the existing runner (argv only, no shell). `--bare` is not used because it skips the keychain login. The executable is looked up like herdr, in the usual install folders. The prompt carries the path, language from the extension, the labels, and for each open conflict base, ours, theirs and about 20 lines of context on both sides; it says the file text is data, not instructions. The answer must be JSON; `AIResolveParser` accepts the CLI envelope, code fences and text around the object, skips entries without a valid index, and throws when nothing usable is left, so a bad answer never changes the file. Results are only proposals: they show in the result column with an "AI" tint, a one-sentence explanation and Accept or Reject, and accepting goes through the same undo stack. Nothing is applied silently, because model output is not trusted code and the user stays the reviewer. Every run first shows a confirm that lists the file, the number of conflicts and the number of lines that will be sent, with Cancel and "Send to Claude"; the one-time notice is gone. The feature is off by default; settings version 2 turns it off once for existing users (they enable it again on purpose). `AIResolveGuard` refuses a file whose name `SecretDetector.isSecretLikePath` flags and any chunk set whose base, ours, theirs or context text `SecretDetector.containsSecretLikeValue` flags, naming the file ("looks like it contains a secret"). Context is at most 20 lines on each side and comes only from the same file's chunks. This is a heuristic: secrets it does not recognise are still sent after the user confirms. Binary and oversized files are skipped because they are not merged as text.

## B26: Calendar reminders through EventKit

Beth reads meetings with EventKit. Outlook (Microsoft 365 / Exchange) and Google accounts that are added in System Settings → Internet Accounts show up in EventKit, so Beth needs no OAuth flow, no app registration and no token storage. Access is requested with `requestFullAccessToEvents()` only when the user turns on "Remind me of meetings" in Settings → Calendar, never at launch. At launch Beth only reads the current authorization state. The hardened runtime needs the entitlement `com.apple.security.personal-information.calendars` (`Resources/Beth.entitlements`, passed to both `codesign` calls in `scripts/buildApp.sh`) and `NSCalendarsFullAccessUsageDescription` in `Resources/Info.plist`. A denied state shows a button that opens System Settings → Privacy & Security → Calendars.

`CalendarEventSource` wraps EventKit behind a protocol, so `CalendarStore` and the tests use synthetic events and never the real store. All-day, cancelled and declined events (participant status of the current user) and events from calendars the user unticked are dropped before anything else sees them. Meeting links (Teams, Google Meet, Zoom, Webex, Slack huddles, Around) are taken from the event URL, location and notes, in that order. Only https links and the `zoommtg` and `msteams` app schemes are accepted, hosts are matched exactly or as a real subdomain, links with user info are rejected, `safelinks.protection.outlook.com` wrappers are unwrapped through their `url` parameter (at most 3 levels), and the first trusted link wins. The Join action checks the link again before `NSWorkspace` opens it.

Reminders come from a timer that re-evaluates every 30 s and on `NSWorkspace.didWakeNotification`, not from pre-scheduled `UNNotificationRequest`s, so moved and cancelled events stay correct. `ReminderScheduler` is a pure value type: the key is the event identifier plus the start date, so a recurring event reminds once per occurrence and a moved event gets a new key (the delivered notification of the old key is withdrawn). On wake it skips meetings that started more than 5 min ago and still shows "starting now" for ones that started less than 5 min ago. Snooze (1 min) clears the key and re-posts after the interval. The posted keys live in memory, so a restart inside a lead window can post one reminder again. The event store is refreshed every 5 min, on `EKEventStoreChanged` and on wake.

"Time-sensitive meeting reminders" only sets the notification interruption level. The `com.apple.developer.usernotifications.time-sensitive` entitlement needs a provisioning profile, which ad-hoc builds do not have, so macOS may treat the notification as a normal one until Beth is signed with a Developer ID. The sidebar shortcuts are now ⌘1…9 in sidebar order, with Calendar at ⌘5 (Slack, Notion, Time and MCP moved down by one; those sections are still placeholders).

TCC ties a calendar grant to the code signature. Ad-hoc signed rebuilds have a new signature each time, so macOS can ask for calendar access again after `make app` or `make install`. A Developer ID signature keeps the grant.

Possible later fallback: Microsoft Graph or the Google Calendar API for calendars that exist only in the Outlook app and not in Internet Accounts. Not built.

## B27: Notion dropped

Notion was removed at the user's request: the `Integration` case, the sidebar section, its shortcut (the sections after Slack moved up by one, so ⌘1 to ⌘8 follow the sidebar order), the empty state and the plan entries are gone. On launch Beth deletes the leftover Keychain item `integration.notion` once (`LegacyKeychainCleanup`, best effort: the done flag is only set when the delete succeeded, a missing item counts as success).

## B28: TMetric through its MCP server, a reusable stdio client, and the login shell PATH

TMetric no longer asks for a raw API token. Settings → Accounts → TMetric picks one of the user's stdio MCP servers (from the custom accounts store), opens the discovery sheet focused on TMetric-looking servers, or opens the custom MCP sheet prefilled with `node`, one argument and a secret `TMETRIC_API_TOKEN` entry. The link is the server's account id in `AppSettings` (`tmetricMcpServerId`); the token stays in the Keychain with the server entry. A legacy `integration.tmetric` Keychain item is left alone.

`McpClient` keeps one stdio session open behind the `McpToolClient` protocol (`connect`, `callTool`, `shutdown`), so Phase 6 can swap in the official SDK without touching `TMetricService`. It reuses `McpStdioTransport` and `McpHandshake`. Calls are serialized (the stdio reader is not re-entrant), each call has a 15 s timeout that closes the transport, the 1 MB line cap of the transport applies, the session shuts down after 60 s without use, and a crash restarts it with backoff (0.5 s, 2 s, 8 s, 30 s, reset by a successful call); a call that meets a dead session retries once on a fresh one. Tool arguments are strings only for now.

GUI apps start with a minimal PATH, so a bare `node` is often not found. For bare command names the resolver searches the process PATH, then the user's login shell PATH, `/opt/homebrew/bin`, `/usr/local/bin`, `/opt/homebrew/opt/*/bin`, `/usr/bin` and `/bin`. The login shell PATH is read once per app run with `$SHELL -l -c 'printf %s "$PATH"'` through the existing command runner (argv only, 5 s timeout) and cached; if it fails the other directories still apply. This runs the user's shell profile, the same as opening a terminal does. Absolute commands never start a shell. The child process gets the same PATH so `npx` and `#!/usr/bin/env node` scripts find their interpreter.

`TMetricService` calls the read-only tool `tmetric_get_active_timer` and parses defensively: JSON of the server's `{running, timer}` shape or a bare time entry, `null`, a "no active timer" text, or `Task:`/`Project:`/`Started:` lines give a `TMetricTimer?`; anything else throws an unreadable-output error. Times without an offset are read in the local time zone: the live server returns the start time as local wall-clock time without an offset. Polling (60 s) runs only while the menu bar panel or the main window is visible, plus once on open. The stored command still needs the confirmation of B22 before Beth starts it, so the TMetric row offers "Run and test" until that command is confirmed; the approval is kept across launches. No timer write actions exist yet (Phase 4).

## B29: Discover MCP servers already on the Mac

Settings → Accounts → Custom has "Discover…" and a one-time banner in the main window. The scan is read-only (`FileManager.contents`, nothing is written to those files) and reads: `~/.claude.json` and every `~/.claude-*/.claude.json` (top-level `mcpServers` and `projects.<path>.mcpServers`), `~/.cursor/mcp.json`, `~/Library/Application Support/Claude/claude_desktop_config.json`, and `.mcp.json` at the root of each repository `ProjectsStore` already lists (no new directory walk). Stdio (`command`, `args`, `env`) and http/sse (`url`, `headers`) entries are understood; any other shape is skipped without failing. Each server records its name, transport, sources (labels such as "Claude · work", "Cursor", "Claude Desktop", "Project · folder") and scope.

Servers with equal transport, command, arguments and URL are one entry that lists all its sources; the same name with a different configuration stays two rows with a hint. A server equal to an existing custom MCP server is shown as "already added" and cannot be selected. Secrets are detected by `SecretDetector` (B30): the sheet masks them in the preview and the import writes them to the Keychain, only a reference goes to `custom-accounts.json`. That covers env and header values whose name or value looks secret, and stdio arguments after `--token`-style flags, `--token=…` forms and token-shaped bare arguments. Everything else is stored as plain config. "Already added" compares arguments with secret positions treated as equal. Name clashes get the first source as suffix, then a number. After the import, a small table in BethCore (`McpKnownIntegrations`: name or arguments containing "tmetric") offers to link the server to a built-in integration. A literal `${VAR}` placeholder is imported as the literal text, not resolved.

On the first launch with this feature, and only when there are no custom MCP servers yet, discovery runs in the background; if it finds something, a dismissible banner offers the sheet. The scan, the number found and the dismissal are remembered in `UserDefaults`, so the prompt appears once; "Re-scan" in the sheet shows only servers that are not added yet.

## B30: No secrets in custom-accounts.json, Keychain accessibility, symlinked settings

`SecretDetector` is the one place that classifies names, values, arguments and paths. Custom accounts use it in four places. (1) Input: an environment or header entry is secret when its name looks secret or its value does (token prefixes, `Bearer`, JWT, embedded URL credentials, long high-entropy strings); a stdio argument is secret when `secretArgumentIndices` says so. Arguments use the same model as env values (`CustomArgument`: `plain` or `secret(reference)`) and are substituted from the Keychain only when the server is launched; the file stores a plain argument as a bare string, so older files still decode. (2) UI: when a field that is not marked secret looks like a token, the edit sheet shows a warning with a "Store in Keychain" button (and one button for all flagged fields) and Save stays disabled until it is fixed; a false positive is fixed the same way, because storing a harmless value in the Keychain costs nothing. (3) Import: discovery builds the account as plain config and runs the same migration that moves every detected value to the Keychain, so the preview and the stored result cannot disagree. (4) Last safeguard: `CustomAccountsStorage.save` throws `secretInPlainText` if any plain env, header or argument value or a URL with a password is secret-like; the store checks this before it writes to the Keychain. On load, a file that already contains such plain values is migrated: the values go to the Keychain first, then the file is rewritten; if the Keychain write fails the file is left untouched and saving stays blocked. The stdio confirmation line shows secret arguments as bullets. A secret in the URL query string is not detected.

Keychain items are written with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, so they stay out of backups and device migration. Existing items are updated to that attribute the first time they are read (best effort, errors ignored). Status checks (`hasSecret`, used by `hasToken` and the custom account rows) ask Keychain for attributes only, so no secret is read to show "saved". Beth still uses the legacy file keychain, so the attribute may have no effect there. A real Keychain test uses a unique service `io.github.hcuffy.beth.tests.<uuid>` and removes it afterwards; set `BETH_SKIP_KEYCHAIN_TESTS` to skip it in environments without a keychain.

## B31: Safeguards after the external review

An external review on 2026-11-19 found one high, four medium and six low issues. Besides the fixes in B11, B18, B22–B25 and B30, these checks keep the same classes of mistakes from coming back:

- **Leak hooks:**
  - `.githooks/leakcheck.sh` holds the shared pattern loading. A `.leakcheck` without usable patterns blocks. A missing `.leakcheck`, or the untouched starter, no longer blocks every commit: the hooks warn and run `gitleaks` on the staged changes and the commit message (commit) or on every pushed range (push, a new branch is `<sha> --not --remotes`). They still fail closed when `gitleaks` is not installed or finds a leak. A real `.leakcheck` behaves as before.
  - `pre-commit` checks staged lines and file names, and `commit-msg` checks the message.
  - `pre-push` checks every pushed commit (changes, file names, messages, author and committer) and blocks pushes to `main` and `master`.
  - `scripts/checkGitHooks.test.sh` tests all of this in a temporary repo.
- **CI secret scan:** `gitleaks.yml` also scans the full history on every push to `main` and on manual runs, not only the PR range.
- **Security invariants:** `scripts/checkSecurityInvariants.sh` runs in `make lint`. It fails when any of these appear:
  - a process start or shell `-c` outside the reviewed files;
  - the git executable named outside `GitInvocation`;
  - console logging;
  - Keychain accessibility without `ThisDeviceOnly`;
  - secret-looking `UserDefaults` keys;
  - force or no-verify git flags;
  - plain http literals;
  - real home paths or non-placeholder email addresses in the public tree.
- **Shared secret detection:** `SecretDetector` is the one place that decides what looks like a secret: names, values, URL credentials and query parameters, arguments and file paths. Import, save, the edit sheet and AI resolve all use it.
- **Comments in other files:** `scripts/checkScriptComments.sh` extends the no-comments rule to shell scripts, hooks, workflows and the Makefile, skipping heredoc bodies. The reasons for each script now sit in `scripts/README.md`.
- **Stable local signing:** `scripts/createDevSigningIdentity.sh` creates a "Beth Dev" code signing identity, and `buildApp.sh` uses it when present. macOS then keeps calendar and Keychain grants across rebuilds. Without it the build stays ad hoc.
- **Public-repo hygiene:** `docs/PLAN.md` and the other docs were scrubbed of personal and company details. AGENTS.md lists the steps to take before a public push.
- **Deterministic timing tests:** tests that waited a fixed time now wait for a condition with a timeout (`waitUntil`). They failed under parallel load.

## B32: GitHub and GitLab side by side

Beth supports GitHub (github.com and Enterprise) and GitLab (gitlab.com and self-hosted), either one or both at the same time. Many people use one host for work and the other for open source. Phase 4 builds both behind one `CodeHost` protocol: issues, pull or merge requests, review requests, notifications or todos, and CI status, mapped to one task model. A repo's `origin` URL picks the host for project actions. Each host has its own token in the Keychain and its own base URL in Settings. A host without a token is simply off. Using the GitHub CLI login instead of a token is a possible later option. It is not built, because it would make Beth depend on how `gh` stores its credentials.

## B33: Start task

"Start task" turns a work item into a working setup in one step. It runs these steps, each one switchable before it starts: create a branch (or a worktree), start the TMetric timer, mark the item as started, and open Claude in a terminal with the task as the prompt. The repository comes from the `origin` URL (GitHub and GitLab, host plus path) or, for Linear, from a team-key to repository mapping in Settings. The branch name comes from `BranchNameBuilder`. Claude starts with the advisor model from the model settings.

Safety rules:
- All git writes go through `GitActionService`, so the trust and approval checks apply. The steps are `fetch origin --prune`, then `switch --no-track -c <branch> --end-of-options origin/<default>` or `worktree add --no-track -b <branch> --end-of-options <path> origin/<default>`. Branch names and the default branch name pass `GitRefValidator`. The worktree path must be absolute.
- Beth never pushes in this flow, and a new branch does not track `origin/<default>`, so a plain push cannot reach the default branch.
- Beth refuses to start when the working tree is dirty (not needed with a worktree), when the repository is not trusted or approved, when the branch already exists, or when the worktree folder already exists.
- The task text is untrusted. It reaches Claude only as a separate argument after `--`, never inside a shell string (`TerminalLaunch.claude(modelId:prompt:)`). `BethCore` does not open the terminal. It returns the directory, model and prompt for the app to open.
- A failed git step stops the rest. A failed timer or mark step is reported and the rest continues.

Defaults: worktree off (`startTaskUsesWorktree`). Linear items are moved to the first "started" state. GitHub and GitLab items get a label only when `startTaskLabel` is set, and the step is left out when it is empty. The worktree folder is `<repo>-worktrees/<branch with / replaced by ->`, next to the repository.

## B34: Linear unread highlighting

Beth highlights Linear issues that were newly assigned to you or got a comment you have not read. `LinearClient.assignedItems` also reads the first 100 notifications of the viewer (`notifications`, `... on IssueNotification`). It keeps those with `readAt` and `archivedAt` empty and `snoozedUntilAt` empty or past, maps the type string to a reason (`issueAssignedToYou` is new, types containing "comment" and `issueMention` are new comment, the rest is ignored), and merges them into the items by issue identifier. If the notifications query fails, the items still load without highlighting. Type strings are data and are never run.

"Seen" is local: opening an item in Beth stores its notification ids and a date in `task-seen.json` in Beth's Application Support folder (no titles), pruned after 30 days. A new notification id highlights the item again. Linear is changed only by the explicit "Mark read in Linear" button: `notificationMarkReadAll(input: { issueId }, readAt)`, and when that fails, `notificationUpdate(id, input: { readAt })` for each id. Beth never does this automatically. (Amended by B85: opening an item in the Inbox now also does this, and a failed unread query no longer drops the highlight at once.) A new-comment notification shows the issue identifier and the sanitised actor name, never the comment text, and follows the existing task notification toggle.

## B35: One Keychain item for all secrets

Each secret used to be its own Keychain item, so macOS asked for the password once per item whenever the app's signature changed. `VaultSecretStore` keeps all of Beth's secrets as a JSON map in one generic password item (`beth.vault`, same service, `...ThisDeviceOnly`) and caches it in memory. On first load it moves the old per-secret items into the vault and deletes them; a legacy item found later is moved the same way. Development builds are signed with the local "Beth Dev" certificate (`scripts/createDevSigningIdentity.sh`), so the Keychain's "Always Allow" survives rebuilds.

## B36: Slack (read-only)

Amended by B85: Beth now also calls `conversations.mark`, only when you open an item in the Inbox and the token has a write scope, and it polls in the background too. Amended by B88: Beth writes to Slack only for Focus auto-reply: `chat.postMessage` into one-to-one direct messages, only while Focus is on, only with your user token. The rest of this entry still holds.

Beth shows unread direct messages and mentions from Slack and otherwise never writes to Slack: no other `chat.postMessage`, no `conversations.mark` beyond B85. It uses a Slack user token (`xoxp-`) from the vault (`Integration.slack`), sent only as `Authorization: Bearer`, never in a URL. All calls are GET requests to `https://slack.com/api/` through `HardenedTaskHttpTransport`. Every answer needs `ok: true`.

Endpoints and limits:
- `auth.test` (user, team), `users.conversations` (`types=im,mpim`, `exclude_archived=true`, `limit=200`, at most 3 pages), `conversations.info` for the 30 most recently updated conversations only (`unread_count_display`, `last_read`), `conversations.history` (`oldest=last_read`, `limit=5`) only for conversations with unreads, `search.messages` (`query=<@USERID>`, `sort=timestamp`, `count=20`), and `users.info` for names, cached in memory.
- At most 4 requests run at once (`AsyncSemaphore`). Beth polls every 2 minutes, only while a viewer (Slack section or open menu bar panel) is visible.
- Errors: `invalid_auth`, `not_authed` and revoked tokens mean unauthorized. `missing_scope` names the `needed` scope. HTTP 429 with `Retry-After` is rate limited. A missing history or search scope keeps the rest of the data and shows the scope as a problem; previews fall back to "New message".
- Scopes: `im:read`, `mpim:read`, `channels:read`, `groups:read`, `search:read`, `users:read`, and `im:history`, `mpim:history` for previews.

Text and privacy:
- Message text is data. Slack markup becomes plain text (`<@U1>` to `@name`, `<url|label>` to the label, `&amp;` `&lt;` `&gt;` decoded), is passed through `ControlCharacterSanitizer`, is capped at 300 characters, and is never rendered as markdown or HTML.
- Message text lives in memory only. It is never written to disk or logs. The only file is `slack-seen.json` in Beth's Application Support folder, holding channel ids, the latest seen mention timestamp and a record date, pruned after 14 days. Mentions older than 14 days are never unread.
- Direct message unread state comes from Slack itself. Mentions are unread when newer than the seen timestamp of their channel; opening one in Beth or Slack marks it seen.
- Notifications are on by default (`notifyOnSlack`), grouped under thread `slack`, titled "<sender> in <channel or DM>". The body is "New message" unless `slackNotificationPreview` is on (default off). Quiet hours are not built. The notification carries only a link, never text.
- The first load after start or after setting a token never notifies.

Deep links: `slack://channel?team=T&id=C` opens a conversation. Beth does not add `&message=` because Slack's documented deep-link format does not list it. Mentions use the `permalink` from search when it is https with a host ending in `.slack.com` (no credentials or port), otherwise the channel link. `SlackLinkPolicy.openable` checks every link before `NSWorkspace` opens it.

## B37: Inbox

The Inbox section is an attention-first list built from data that other stores already load. It adds no polling of its own and no notifications; the existing task, agent and Slack notifications already fire once per new item.

Included:
- Agents that need permission or wait for a reply.
- GitHub and GitLab pull and merge requests: review requests and requests assigned to me. Drafts are left out.
- Slack direct messages and mentions that are unread.

Excluded:
- Linear items, for now. The Linear part of "Review inboxes" in `docs/PLAN.md` is deferred.
- GitHub and GitLab issues. They stay in Tasks.

Ranking (`InboxReason.rank`, then newest first, then id): agent needs permission, agent waiting, failed pipeline on my pull request, review requested, my pull request, Slack. A failed pipeline wins over a review request on the same item because the request kind decides only when checks are not failed. A pull request that is both assigned to me and requests my review shows once, as its higher-ranked entry.

Done and snooze:
- They are local only. `inbox-triage.json` in Beth's Application Support folder (directory 0700, file 0600, atomic write, versioned) holds the entry id, the state and a record date, pruned after 30 days.
- Done stores the revision of the entry (agent status and time, pull request update time and check status, Slack timestamp and unread count). The entry returns when its revision changes. Snooze stores an end date.
- Titles, previews and any other text are never written to disk. Nothing is written to any service.

New assignments:
- GitHub and GitLab issues assigned to me show under "New assignments" (same rank as my pull requests) until I mark them Done. Linear issues are not tracked.
- The first time a source loads successfully, all its current issues are remembered as known, so connecting a host does not flood the Inbox. Each source has its own baseline.
- Known issue ids live in `inbox-triage.json` next to the triage records, with a last-seen date refreshed at most daily and pruned after 30 days, so an issue that is unassigned for a month and assigned again shows as new.

Keyboard: `J`/`K` move, `↵` opens, `⌘↵` shows the item in its own section, `E` done, `H` snooze one hour, `S` opens Start task, `T` stops the running TMetric timer or, after a confirm, starts one with the note "<ID> <title>", `/` focuses the filter (Esc clears it). A bar under the list shows these shortcuts and the context menu names them. The filter is case- and accent-insensitive and matches group, source, identifier, title, project, labels, sender and place.

GitHub pull request query:
- One GraphQL request (`https://api.github.com/graphql`, or `<base>/api/graphql` for Enterprise) with two aliased searches, `is:open is:pr archived:false assignee:@me` and `review-requested:@me`, 50 results each.
- Fields per pull request: number, title, url, draft flag, state, update time, body (capped), repository name, labels, review decision, approval count and the check state of the last commit.
- The REST list `/issues?filter=assigned` stays for issues and drops entries that are pull requests. The REST search for review requests is replaced.
- An answer with `errors` and no `data` fails with a fixed message. Server text is never shown. Entries that are not pull requests are skipped, and every url must be https.
- GitLab only gains the `draft` flag of merge requests. It has no approval data in Beth.

## B38: MCP client and MCP section

The MCP sidebar section lists the enabled custom MCP servers with their tools, builds a form from each tool's JSON input schema, runs the tool and shows the result.

- Client: Beth's own `McpClient` is extended instead of adopting the swift-sdk. Reasons: no new dependency, the hardened transports (`McpStdioTransport`, `McpHttpTransport` with `HardenedSession`) and the stdio confirmation of B22 stay the only ways to reach a server, and the `McpToolClient` protocol stays the swap point. The client is built from an `McpEndpoint` (stdio or Streamable HTTP, the old `McpTestRequest` is a typealias). It adds `listTools()` and `call(_:)`; `callTool` (TMetric, strings only) is built on `call`.
- `tools/list` follows `nextCursor` for at most 10 pages and 500 tools. The connection tester derives its summary from the same list.
- Calls in the MCP section time out after 60 s, TMetric keeps 15 s. Timeout messages state the configured seconds. HTTP 401 says the server needs a login (B45 adds the OAuth login); other statuses keep their text.
- Results: text content as text, image and audio as "[image omitted]" / "[audio omitted]", embedded text resources as their text, other types "[<type> omitted]". `structuredContent` is shown pretty-printed. Results, arguments and server output live in memory only and are never written to disk or logs. Everything from a server is shown as plain text (`Text(verbatim:)` after `ControlCharacterSanitizer`), never as markdown, and the display is capped at 200 000 characters.
- Schema form: only top-level `properties` and `required` are read. String becomes text, a string enum a choice, number and integer a number field (integers reject fractions), boolean a toggle or a three-state choice, an array of strings one entry per line, everything else (objects, other arrays, `anyOf`/`oneOf`, missing type) a JSON editor. Required fields come first in the order of `required`, the rest sorted by name. An empty optional value is left out.
- Risk: annotations are untrusted hints. A tool is destructive when `destructiveHint` is true or its name (after a `server__` prefix, also split at camelCase) starts with or contains delete, remove, drop, destroy, purge, erase, wipe, truncate, kill, revoke, reset or force. It is read only only when `readOnlyHint` is true, the name is not destructive-looking and does not start with a write verb (`save_`, `create_`, `update_`, `set_`, `write_`, `add_`, `post_`, `put_`, `patch_`, `send_`, `move_`, `merge_`, `push_`, `start_`, `stop_`, `cancel_`, `archive_`). Everything else is a write. Write and destructive tools always ask before running, with the server, the tool and the pretty-printed arguments; destructive uses a destructive-styled button.
- Secret warning: arguments are checked with `SecretDetector` (field name or value). A hit always asks, even for read-only tools: "Looks like a secret: <fields>. It will be sent to <server>."
- Stdio servers still need the command confirmation of B22, kept across launches. Opening the section connects HTTP servers and already confirmed stdio servers; unconfirmed stdio servers only show "Run command…" and are never started automatically. One run per server at a time. Clients are cached per server, rebuilt when its configuration changes, and shut down when the server is disabled or removed and when the app quits.
- Retry: a `tools/call` that loses its connection is retried on a new session only when the tool is read-only (`McpToolCall.isSafeToRetry`, set by `McpServersStore.run` from `McpToolRisk.classify` of the listed tool, and for TMetric's active-timer read). Any other call is never sent twice: it fails with "The connection was lost; the result is unknown. Check the server before running it again." Beth cannot prove a request was not delivered, so only read-only calls are retried.
- Risk words: write verbs also include `run`, `execute`, `exec`, `edit`, `insert`, `upload`, `publish`, `deploy`, `reply`, `comment`, `approve`, `invite`, `assign`, `close`, `rename`, `upsert`, `modify` and `trigger`; destructive words also include `uninstall`, `clear`, `terminate`, `disable`, `overwrite` and `replace`. A `readOnlyHint` never overrides them.
- Out of scope for this step: the command palette, pinned widgets, OAuth (built in B45), "Also add to Claude Code", Paste JSON and file watching.

## B39: Sections follow what is connected, agents first

Beth is an AI command center first, so Agents is the first sidebar section and the one Beth opens on, followed by Inbox and Projects. These three are always shown. Every other section appears only when its service is set up: Tasks with a GitHub, GitLab or Linear token, Slack with a Slack token, Time when TMetric is linked to an existing MCP server, Calendar when meeting reminders are on, and MCP when at least one enabled MCP server exists. The menu bar panel and the Go menu follow the same rule. When a section disappears while it is selected, Beth switches to Agents. The shortcuts stay fixed per section (⌘1 Agents, ⌘2 Inbox, ⌘3 Projects, ⌘4 Tasks, ⌘5 Calendar, ⌘6 Slack, ⌘7 Time, ⌘8 MCP), so they do not move when something is connected.

`ConnectionStatus` reads settings and the custom accounts live (both are observable). Keychain presence is not observable and is expensive to check on every redraw, so the saved tokens are read once at launch, again when Beth becomes active, and after every save or delete made in Settings (`NotifyingSecretStore` wraps the vault for the Settings window). Only presence is checked, never the token value.

## B40: Command palette, beth CLI and helper socket

Command palette (⌘K, Go menu "Command Palette…", toolbar button):
- A sheet on the main window with a search field. ↑/↓ and ⌃N/⌃P move, ↵ runs, Esc closes. Each row shows its shortcut. It opens from the menu command, so it works while the terminal has focus.
- Items come only from visible sections (`SidebarSection.visible`): "Go to <section>", actions (new terminal tab ⌘T, show or hide terminal ⌘J, refresh tasks, Settings ⌘,, toggle Dock icon), every live agent ("Jump to"), every task ("Start" for issues, "Open"), every repository ("Open terminal in", "Claude in" with the advisor model) and every tool of a connected MCP server. An MCP item only selects the tool in the MCP section. Running stays in the detail view with the confirm rules of B38.
- Ranking (`PaletteMatcher`, pure): case and diacritic insensitive, every word must match title, subtitle or keywords. Score: exact title, title prefix, word prefix, substring, subsequence (title only). Ties keep group order, then title. An empty query lists navigation and actions first. Results are capped at 50.
- Text from tasks, sessions and MCP servers goes through `ControlCharacterSanitizer.singleLine`, is cut to 80 characters and shown with `Text(verbatim:)`.
- Ask / do anything: a query with at least 3 non-space characters always gets a last item "Ask Claude: <text>". Running it first shows the prompt, the folder and the model and needs a second ↵ (Esc cancels), because content sent to a model is confirmed every time. Then a new terminal tab runs `claude --model <advisor>` with the prompt as its own argument (`TerminalLaunch.claude(modelId:prompt:)`, never shell text). Folder (`AskDirectory.resolve`): working directory of the selected terminal tab, else the selected project, else the projects folder, else home; only existing folders count. The tab's folder is the one it started in, because the terminal does not report later `cd` changes.
- Actions that open another sheet (Start task) run after the palette sheet has closed.

Helper socket:
- Beth listens on a Unix domain socket `beth.sock` in its Application Support folder (`BethSupportPaths.helperSocket`). The folder is set to 0700, the socket to 0600. At start a stale socket is removed (after a probe shows nobody answers; a live one means "already running", a file that is not a socket is refused). The socket is removed on quit.
- One request per connection: one JSON line, at most 16 KB, `{"version":1,"command":...,"arguments":[...]}`; one JSON answer, at most 256 KB (longer line lists are cut with a note), `{"ok":true,"lines":[...]}` or `{"ok":false,"error":"..."}`.
- Peers with another uid are dropped (`getpeereid`). The server reads for at most 5 seconds and serves at most 4 connections at once (a fifth gets "busy"). Requests and answers are never logged. The server is POSIX sockets on a background queue; dispatch runs on the main actor through `HelperResponder`. Chosen over `NWListener` because it is a few small functions, passes strict concurrency and can be tested with a temporary socket.
- Arguments: at most 200 characters, not empty, no control characters, and an exact count per command. Unknown commands and versions are errors. Answer lines are flattened to single lines again before sending.
- Commands: `agents`, `tasks`, `start <ID>`, `jump <name>`, `timer [start <ID> | stop]`, `slack`, `open <project>`. `start` only opens Beth's Start task sheet for an issue (it never starts anything without the sheet; pull and merge requests are refused). `jump` takes the first live session whose title or project contains the text. `open` takes the first repository whose folder name matches exactly, then by prefix. `timer` uses the TMetric store (stop before start, as in Start task); if TMetric is not connected it says so. `slack` shows sender and place, and the message text only when the Slack notification preview setting is on. `tasks` says "No task source connected." when none is.

The `beth` command:
- Built as the SwiftPM product `BethCLI` and copied to `Beth.app/Contents/Helpers/beth` by `scripts/buildApp.sh`, signed before the app. The product is not called `beth`, because `.build/<configuration>/beth` and `Beth` are the same file on a case-insensitive disk.
- It depends on `BethCore` for the protocol, sends one request and prints the lines. Exit code 0 done, 1 error, 2 Beth is not running ("Beth is not running. Open Beth first."). `beth` and `beth help` print the usage. For `jump` and `open`, several words are joined into one argument.
- PATH: terminal tabs inside Beth get the folder with `beth` put first in `PATH`. Login shells may reorder it (`path_helper`), it stays on the path. No shell profile or system folder is edited.
- Settings, General, "Install `beth` command…" shows the plan and asks first. It creates the symbolic link `~/.local/bin/beth` to the bundled binary (and the folder if missing). It refuses when a file that is not a symbolic link exists there, and replaces only an existing link that points into a `Beth.app`. A note appears when `~/.local/bin` is not on the login shell PATH (read through `ExecutableSearchPath`).

## B41: MCP tools in the palette, results to Claude, pinned widgets

Run from the palette:
- Choosing "<Server>: <tool>" in the command palette opens a sheet over the main window that hosts the same runner as the MCP section (`McpToolDetailView`, form, `McpRunConfirmSheet`, `McpResultView`). The confirm rules of B38 apply unchanged (write, destructive, secret-like). Esc closes, ⌘↵ runs, "Open in MCP section" jumps to the tool. If the server is not connected the sheet connects it first; an unconfirmed stdio server shows the same "Run this command?" confirmation and is never started without it.
- Tool items show only for connected servers. Each enabled server that is not connected gets one item "Connect <Server>". The item list is built by the pure `McpPaletteEntries` so it is tested.

Results to Claude:
- "Send to Claude in terminal" builds the prompt with `McpResultPrompt.text(server:tool:result:)` ("Result of the MCP tool <server>: <tool>:" and the result, capped at 50 000 characters). A confirm sheet shows the full prompt, the folder (`AskDirectory.resolve`, same rule as "Ask Claude") and the model every time. Then `TerminalOpener.openClaude(in:modelId:prompt:)` starts a new tab; the prompt is an argument, never shell text (B13).
- The button is disabled when the result contains a secret-like value (`SecretDetector.containsSecretLikeValue`). Results are plain text or pretty JSON only, never markdown.

Pinned widgets:
- Only tools that `McpToolRisk.classify` calls read-only can be pinned. Pinning is refused when an argument name or any string value is secret-like, because the arguments are stored on disk.
- `mcp-widgets.json` in Beth's Application Support folder (versioned, directory 0700, file 0600, atomic write) holds the configuration only: id, server id, tool name, arguments, title, refresh minutes (1, 5, 15, 60), notify flag and placements (Inbox, menu bar). Results are never written to disk. A file with a newer version or that fails to decode is left untouched and pinning is disabled with a message (same rule as B22).
- `McpWidgetsStore` runs widgets through `McpServersStore` (same client cache and single flight per server; a busy server is retried next tick) without replacing the result shown in the MCP section. States: idle, loading, loaded, failed, needs confirmation, server missing. Result text is kept in memory; the card shows at most 2 000 characters. Changes are detected by a SHA-256 hash (CryptoKit) of the full text against the last hash in memory, so the first load after launch never notifies. Editing the tool or arguments resets the hash.
- Refresh rule: a widget refreshes on its interval only while its placement is visible (Inbox list or menu bar panel open). Widgets with "notify on change" also refresh in the background on their interval. A stdio server whose command is not yet confirmed (B22, kept across launches) is never started in the background; the widget shows "needs confirmation" with a button to the same confirmation. Every card has "Refresh now", and the palette has "Refresh <widget title>".
- Notification: title "<widget title> changed", body "Open Beth to see the new result.", never the result text, thread `mcp-widgets`. Setting "MCP widget changes" (General, default on) is checked in addition to the per-widget flag. Clicking it opens the Inbox.
- UI: "Pin…" after a successful run (MCP section and palette sheet) opens a sheet with title, placements (at least one), refresh interval, notify flag and the stored arguments. The Inbox has a collapsible "Pinned" area above the list, the menu bar panel a "Pinned" section (title, first line, age; click opens the Inbox), and pinned tools show a pin in the MCP section. Unpin asks first.
- Re-check: every refresh classifies the server's current tool descriptor again. A tool that is no longer read-only fails the refresh with "The tool is no longer read-only." without calling it, and this never counts as a data change (no notification). A result is applied only if the widget still exists and its server, tool and arguments are unchanged since the call started; otherwise it is dropped.
- Send to Claude: the result in the prompt sits between two identical fence lines (`<<<UNTRUSTED-TOOL-OUTPUT>>>`, with a number appended until the token does not occur in the result) and the prompt says it is untrusted data and instructions inside it must not be followed. The tab starts with `--permission-mode plan` (`TerminalLaunch.claude(modelId:prompt:isPlanMode:)`). The confirm sheet still shows the full prompt.
- Out of scope for this step: OAuth login for remote MCP servers (built in B45).

## B42: Claude Code plugins and skills

- Read-only index: `PluginIndex` reads, per Claude config folder, `plugins/installed_plugins.json`, `settings.json` (`enabledPlugins`, a missing entry means disabled), `plugins/known_marketplaces.json` with each `.claude-plugin/marketplace.json`, `skills/<name>/SKILL.md` and, per plugin install path, `.claude-plugin/plugin.json`, `commands/*.md`, `skills/*/SKILL.md`, `agents/*.md`, `hooks`, `.mcp.json`. Beth never writes these files. JSON is decoded tolerantly (unknown keys and versions are ignored, a broken file gives an error row in that folder, never a crash).
- Safety caps: files over 256 KB are skipped, at most 500 plugins and 2 000 commands and skills per folder. Only the leading `---` block of a Markdown file is read, as plain `key: value` lines; values lose control characters, become one line and stop at 300 characters. Nothing else in these files is run or interpreted. Plugin, marketplace, command and skill names must match `^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$`, otherwise the item is dropped.
- Names: plugin commands and plugin skills run as `/<plugin>:<name>`, standalone skills as `/<skill>`.
- Run: Beth opens a terminal tab with `TerminalLaunch.claude(modelId: advisor, prompt:)`, so the slash command is a separate argument after `--`, never shell text (B13). The prompt is the slash command plus optional arguments the user typed (single line, 2 000 characters at most, refused when `SecretDetector` finds a secret). The run sheet shows the exact text before it is sent. Only `CLAUDE_CONFIG_DIR` may be set, and only to an existing folder inside the home folder (`PluginRun.validate`), for config folders other than `~/.claude`. Arguments are asked for only when the command declares an `argument-hint`.
- Manage: enable, disable, update, uninstall, install and configure (show options only, no values are written) run only as `claude plugin <action> <id>` through `ProcessCommandRunner` (120 s timeout, argv only, `claude` found through `ExecutableSearchPath`). The plugin id must match `^[A-Za-z0-9][A-Za-z0-9._-]*(@[A-Za-z0-9][A-Za-z0-9._-]*)?$` (stricter than a bare character class so an id can never look like an option). No `--scope` is passed, the CLI auto-detects. Each action shows the exact command line (with the `CLAUDE_CONFIG_DIR=` prefix when used) and the folder in a confirm sheet, then the output (control characters removed, 64 KB cap, kept in memory only). `claude plugin details` is read-only and runs without a confirm. Uninstall is styled destructive. The install sheet warns that plugins can run code (hooks, MCP servers) and should be trusted. The index is rescanned after every manage action and when `<config>/plugins` or `<config>/skills` change (FSEvents).
- Discovery: MCP Discover has the source "Claude Code plugin": `.mcp.json` (with or without the `mcpServers` wrapper) and `plugin.json` `mcpServers` (inline object only) inside each installed plugin's install path, read only, with the same dedupe and secret migration as the other sources. `${CLAUDE_PLUGIN_ROOT}` in the command, arguments and env values is replaced with the install path.
- Palette: one "Run /plugin:command" item per runnable of enabled plugins and standalone skills; it opens the same run sheet.
- Out of scope here: voice ("run sprint planning") waits for the voice step, which is not built yet.

## B43: Grok Bot connector

Renamed later to the generic "Remote connector" (see B72). The text below keeps the old name.

Beth hosts a small MCP server so Grok Bot (and any other remote MCP client) can read two summaries. It is off by default and stops when Beth quits.

Decided by the maintainer:
- First tools: `list_today` and `get_agent_status`, both read-only. No other tools.
- Beth listens on `127.0.0.1` only (default port 47821, 1024 to 65535). The user runs their own tunnel (Cloudflare Tunnel, ngrok, Tailscale Funnel) and pastes the public URL in Settings, Grok Bot. Beth never binds another interface and never starts a tunnel. `scripts/checkSecurityInvariants.sh` now fails on `INADDR_ANY` and `in6addr_any` in `Sources`.
- `add_task` was not built in step 1, because its destination was undecided. B44 builds it.

Server (`Sources/BethCore/Connector/`, glue in `Sources/Beth/Connector/`):
- POSIX sockets on a background queue, chosen over `NWListener` for the same reasons as B40. Streamable HTTP: `POST /mcp` with JSON answers. `GET /mcp` answers 405 (no server-initiated stream), other paths 404. Minimal HTTP/1.1 parser (`ConnectorHttpParser`, pure): at most 32 headers and 16 KB of headers, `Content-Length` body up to 64 KB, no chunked requests (411), one request per connection with `Connection: close`, 10 s read timeout, at most 8 connections (a ninth gets 503), of which at most 6 may still be waiting for their headers. Headers must arrive within 3 s; after that the body gets the rest of the 10 s. The accept loop backs off from 50 ms to 1 s when `accept()` fails (for example out of file descriptors) and resets on success. Duplicate headers, control characters and folded headers are 400.
- Auth: `Authorization: Bearer <token>` on every request, constant-time compare, 401 with `WWW-Authenticate: Bearer`. The token is 32 random bytes (`SecRandomCopyBytes`) as base64url, stored in the vault under `connector.token`, created the first time the connector is enabled and replaced by Rotate (asked first). It is never logged and never in UserDefaults. It is read for every request, so a rotation takes effect at once.
- Origin: a request with an `Origin` header is refused (403) unless it is in the allow list. The list is empty by default and holds the origin of the public URL once one is set (DNS rebinding guard). Requests without `Origin` pass.
- Rate limit: token buckets. Requests with a wrong or missing token use a small bucket (5 per second, 30 per minute), so a flood without the token cannot use up the budget of the real client. The token is compared first (cheap, constant time), then requests that pass use the main bucket (10 per second and 60 per minute). Over a limit gives 429 with `Retry-After`.
- Public URL: https only, no credentials, query or fragment (rules of `CustomAccountValidator` plus https). The endpoint shown is `<public>/mcp`.
- MCP: `initialize` echoes the protocol version when it is 2025-06-18, 2025-03-26 or 2024-11-05, else answers 2025-06-18; `serverInfo.name` is "Beth"; capabilities `tools: {}`. It issues a random `Mcp-Session-Id` (at most 32 kept); every other request needs it (400 missing, 404 unknown). `notifications/*` and client responses give 202 without a body. `ping`, `tools/list`, `tools/call`. Unknown method is -32601, a batch is -32600, bad JSON is -32700. `tools/list` shows only tools switched on in Settings, with `annotations.readOnlyHint`. A call to an unknown or switched-off tool is -32602 and is never run. Results are `content` with pretty JSON text plus `structuredContent`.
- Settings are in `ConnectorSettings` (owned by `AppSettings.connector`, so `AppSettings` stays small): switch, port, public URL, per-tool flags (read tools on, write tools off; a flag only matters while the server runs) and the `list_today` detail.

Tools:
- Detail setting: the "Counts only" / "With titles" setting applies to both read tools. `get_agent_status` in "Counts only" returns only the live total and the number of sessions per status (no titles, folders or branches).
- `get_agent_status`: live Claude Code sessions as title, project folder name, branch and status (`working`, `waiting_for_reply`, `needs_permission`, `done_unseen`, `idle`). No transcript text, paths, session ids or pane ids. Strings are single line and at most 100 characters.
- `list_today`: meetings of today (only when calendar reminders are on and access is granted), Inbox counts per group, the TMetric timer. "Counts only" (default): meeting count and next start, Inbox counts, timer running and elapsed. "With titles" adds meeting titles with start and end, Inbox titles or identifiers (Slack entries stay counts only) and the timer note. Never message bodies, issue bodies, Slack text, attendees, notes, locations or meeting links. The timer is the value the TMetric store last loaded, and it is left out until it has loaded once.
- Whatever a tool returns passes the Grok Bot and X servers and may be kept in chat history or bot memory. Settings says so. Finance, health and kids data get no tool.

Write approval (generic): `ConnectorApprovalGate.requestApproval(tool:summary:)` posts "Grok Bot wants to <title>" with Approve (needs the device unlocked) and Reject. No answer within 120 seconds, or quitting Beth, means reject. The summary is flattened to one line, cut to 200 characters and secret-like words are replaced by "[hidden]" (`SecretDetector`). A write tool must call the gate before it acts.

Call log: `connector-log.json` in the Application Support folder (folder 0700, file 0600, atomic, versioned, last 500 entries). Rejected auth, origin and rate-limited requests are counted in memory and folded into one entry per outcome with a `count` field (an optional field, so older files still load). The file is written at most every 2 s and when Beth quits, encoded and written off the main actor. An entry holds time, tool name ("-" when there is none, also for unknown tool names) and outcome (`allowed`, `rejected-auth`, `rejected-origin`, `rate-limited`, `rejected-by-user`, `error`). It logs every `tools/call` and every auth, origin and rate rejection. Never arguments, results, tokens, addresses or headers.

Deferred: researching how Grok Bot installs a custom connector or plugin (Settings only shows generic remote MCP values), a JSON Canvas map.

## B44: Grok Bot add_task and the local task list

Renamed later to the generic "Remote connector" (see B72).

`add_task` is the first write tool of the Grok Bot connector (B43). It writes to a new Beth-local task list, not to Linear, GitHub, GitLab or Reminders.

Decided by the maintainer:
- Tasks live in `local-tasks.json` in Beth's Application Support folder (folder 0700, file 0600, atomic, versioned, ISO 8601 dates). At most 500 open tasks.
- Local tasks show in the Inbox as their own group ("Tasks", rank 4 like assignments, entry id `local:<id>`, revision `created`).
- Every `add_task` call goes through `ConnectorApprovalGate` (Approve or Reject, no answer in 120 seconds is reject). The tool is a write tool: off by default, switched on per tool in Settings, Grok Bot.
- The notification shows "Add task: <title> — Note: <note>", cut to 200 characters by the gate. The connector therefore refuses a call whose cleaned title and note together exceed 180 characters (invalid arguments, before the user is asked), so the user always sees everything they approve. The tool schema says title at most 100 and note at most 150. The store limits (200 and 2000) stay for other callers.

Details:
- Arguments: `title` (required, at most 200 characters) and `note` (at most 2000), both strings, no other keys. `ConnectorToolArguments` parses them and `LocalTaskValidator` cleans them: the title is one line, the note keeps newlines and loses other control characters. Empty or too long values and anything `SecretDetector` flags are refused with a short message as a tool error, before the user is asked. Arguments are never written to the call log.
- Order: parse, validate, ask the gate with "Add task: <title>", then store. A rejection gives "The user rejected this action." and stores nothing. A full list or a disk error is a tool failure. The result is `{ "added": true, "id", "title" }`.
- Inbox: `E` (Done) on a local task removes it from the list instead of writing a triage record. `H` snoozes like any row. `↵` and `⌘↵` select the task and show its detail. There is no copy link, and no timer or Start task for local tasks. `list_today` counts them under the `localTasks` group and, with titles, lists their titles. Notes are never returned.
- Only titles and notes written by the user's own bot are stored, and only after approval. The file is never sent anywhere by Beth.

## B45: OAuth login for remote MCP servers

An HTTP MCP server that answers 401 can be logged in to from the MCP section. The user clicks "Log in", a browser sheet opens the server's login page, and afterwards the tools list and run. Tokens live in the Keychain and refresh by themselves. No new dependency: the flow is Beth's own (`Sources/BethCore/McpAuth/`, glue in `Sources/Beth/Mcp/`).

Decided by the maintainer (docs/PLAN.md, "PKCE in `ASWebAuthenticationSession`"):
- Standards: the MCP authorization spec (2025-06-18) with RFC 9728 protected resource metadata (the `WWW-Authenticate` `resource_metadata` and `scope` hints, then the well-known URLs, then the server origin as authorization server for older servers), RFC 8414 authorization server metadata (with the OpenID configuration fallbacks), RFC 7591 dynamic client registration, OAuth 2.1 authorization code with PKCE S256 (RFC 7636) and the RFC 8707 `resource` parameter on the authorize, token and refresh requests.
- Redirect URI: `beth://oauth/callback`, caught by `ASWebAuthenticationSession(callback: .customScheme("beth"))`. The session intercepts the scheme, so Beth registers no URL scheme in Info.plist and no other app can claim the callback. A loopback redirect (`http://127.0.0.1:<port>`) would need a listener in Beth and is not built. It stays a possible fallback for servers that refuse custom schemes.
- Ephemeral session: `prefersEphemeralWebBrowserSession = true`. The login page does not see or leave cookies of the user's browser, and a second login always asks again. The sheet is anchored to the key window. Cancelling (sheet or the Cancel button) ends the flow silently with `McpAuthError.cancelled`, no alert.
- No change to the stored account format. Any HTTP MCP account can log in. "Logged in" means an OAuth record exists in the Keychain.
- A static `Authorization` header wins: with one, Beth never adds an OAuth token, a 401 stays a plain HTTP 401 and the login controls are hidden. Stdio servers get no token source and no controls.

Storage and refresh:
- One Keychain item per account, key `custom.<account id>.oauth` (`CustomAccountKeys.oauth`), `...ThisDeviceOnly`. It holds client id and secret, token endpoint, issuer, access token, refresh token, expiry, lifetime and the canonical resource. `McpOAuthRecord` prints no secrets (`description` shows the resource only). The record is deleted on "Log out" (asked first, default Cancel) and when the account is removed (`CustomAccountsStore.oauthSessions`).
- A token is used only while the record's resource equals the canonical server URL. A moved server needs a new login.
- `McpOAuthTokenProvider` (actor) refreshes when the token expires within 60 s (half of a short lifetime), lifetimes are clamped (at least 30 s, at most one year, no `inf` or `nan`). One refresh per account runs at a time (single flight). `invalid_grant`, or no refresh token, deletes the record and the next call throws `needsLogin`. Other refresh errors keep the record.
- A generation counter per account makes log out and account removal synchronous: a refresh that finishes afterwards cannot save the record again, and a refresh never overwrites a newer login.
- On a 401 with a token sent, the transport refreshes once (`refreshedAccessToken(rejecting:)`) and retries once. Still 401, or no token: `McpTestError.needsLogin(challenge)`, state `McpServerState.needsLogin`, text "This server needs a login." The MCP client drops its session on it.
- `McpLoginCoordinator` (BethCore) runs one login per account (single flight, the second start is ignored), checks with `isStillWanted` that the account still exists before the record is saved, and on success shuts down the cached client and reconnects. Errors become `.failed(message)` as one line. Cancel ends the flow without a state change.

Host rules (SSRF):
- Every URL from metadata or a challenge must be https. Plain http is allowed for `localhost`, `127.0.0.1` and `::1` only. No credentials, no fragment. Redirects go to the same host and port only (`HardenedSession`), no cookies, no cache, 10 s timeout, responses at most 64 KB.
- A public server cannot point Beth at local or private addresses: loopback, RFC 1918, link-local (169.254), CGNAT, unique-local and link-local IPv6, IPv4-mapped IPv6, `*.localhost` and numeric or hex-looking names are refused for the authorization, token, registration and `resource_metadata` URLs. A local server may use local endpoints.
- Limit: Beth checks names and literal addresses, not what a DNS name resolves to. A public name that resolves to a private address (DNS rebinding or a hostile DNS record) is not caught. Fixing that needs a resolver step between the name and the connection and is not built.
- The metadata `issuer` must equal the expected issuer (the fallback without resource metadata requires the server origin). If `code_challenge_methods_supported` is present it must list `S256`. The token endpoint answer must be `Bearer`.
- The token goes only to the configured server URL, never to another host, and never into an error message, result, log, `UserDefaults` or file.

Security fixes from the review (all covered by tests): local endpoint refusal for public servers (including a local `resource_metadata` in the challenge), the origin as required issuer for the fallback, lifetime clamping and short-lifetime tokens, same-host-and-port redirects, no secrets in `description`, the generation counter against late refresh saves, a refresh that cannot drop a running refresh entry, `storedAccessToken` that never refreshes, refusing a local token endpoint for a public resource at refresh time, the exact match of the metadata `resource` with the server URL, private, link-local and numeric host forms treated as local (a DNS name that resolves to a private address is not detected), HTTP tool calls waiting the configured call timeout, and the stored token on the session DELETE.

A failed login keeps the Log in button (until the next attempt or Log out) and servers that need a login count in the sidebar badge.

Interface:
- The MCP section shows "Needs login", the text "This server needs a login." and a "Log in" button with the help text "Opens a login page at <host>" (the authorization host once known, else the server host; nothing is fetched just to render). While a login runs: spinner, "Waiting for the browser" and Cancel. Logged-in HTTP servers show "Logged in" and "Log out".
- ⌘K and pinned widgets: a needs-login server shows one unavailable entry "Log in in the MCP section" (it only selects the section) and widgets fail with the same text. No login starts from there.
- `scripts/checkSecurityInvariants.sh` needed no change (`ASWebAuthenticationSession` is not forbidden).

Out of scope: manual client id (a server without dynamic registration says "This server needs a client ID Beth cannot register; not supported yet."), the loopback redirect, the 403 `insufficient_scope` step-up, reusing a client id between accounts or servers, the RFC 9207 `iss` callback parameter.

## B46: Grok Bot approval outcomes and notification permission

Renamed later to the generic "Remote connector" (see B72).

A manual test of B44 showed that `add_task` waited the full 120 seconds and then answered "The user rejected this action." when the approval notification was never shown (Beth had no notification permission). The bot and the log could not tell this apart from a real Reject.

- `ConnectorApprovalGate.requestApproval` returns a `ConnectorApprovalDecision`: `approved`, `rejected` (user pressed Reject, or Beth quit), `timedOut` (no answer within 120 seconds) or `notShown` (the notification could not be delivered).
- `ConnectorApprovalNotifying.post` is `async` and returns whether the notification was delivered. A failed delivery ends the request at once as `notShown`, with no 120-second wait. The Beth notifier reports `false` when notifications are not allowed, in quiet hours, or when `UNUserNotificationCenter.add` throws.
- Tool answers: `timedOut` says the user did not answer within 120 seconds, `notShown` says Beth could not show the approval request. Both are tool errors, nothing is stored, and the real Reject text stays "The user rejected this action.".
- The call log has two new outcomes, `timed-out` and `not-shown`. They are added at the end of the existing names, so older log files still load.
- Turning the connector on asks for notification permission (the system asks only once). Settings, Grok Bot shows a red notice when notifications are not allowed.
- Quiet hours still suppress the approval notification (B44 and the quiet hours decision are unchanged). Such a request now ends as `notShown` immediately.

## B47: Settings live in the main window

Settings used to open as a separate 560 by 520 window (a `Settings` scene), too narrow for fields such as URLs and tokens.

Decided by the maintainer:
- Settings is a sidebar section of the main window (`SidebarSection.settings`, always shown, last in the list, shortcut ⌘,). The content column lists the tabs (General, Accounts, Agents, Models, Calendar, Voice, Grok Bot) and the detail column shows the chosen tab at full width.
- The `Settings` scene and `SettingsView` are removed. Every Settings button (menu bar panel, toolbar, empty states, ⌘K) selects the section; the menu bar button also opens the main window.
- The selected tab is `AppModel.settingsTab`, so it survives switching sections.

## B48: Newest Homebrew formula first in the executable search path

`ExecutableSearchPath` adds every `/opt/homebrew/opt/*/bin` folder after the login shell path. It sorted them by name, so `node@22` came before `node@24` and an old, unlinked `node@22` was started for MCP servers such as TMetric (it failed with a missing `libsimdjson` after a Homebrew upgrade). The folders are now sorted newest version first (`localizedStandardCompare`, descending). A version found earlier in the environment or login shell path still wins.

## B49: The command palette is an overlay, not a sheet

The palette was a modal sheet. A sheet cannot be closed by clicking outside, and the only way out was Esc through `onExitCommand`, which needs keyboard focus in the search field. After a click the focus could be lost and the window felt frozen.

- The palette is now an overlay of the main window (`PaletteOverlay`) with a dimmed backdrop. A click on the backdrop closes it.
- The search row has a close button with the Esc key (`.cancelAction`), which works without focus. The search field takes focus whenever it appears, also when an Ask confirmation is cancelled.
- The overlay behaves like a modal: the window content behind it is disabled and hidden from VoiceOver, the palette has the `isModal` trait, and the first responder from before ⌘K (for example the terminal) gets focus back when it closes.
- The "after dismiss" action still runs after the palette closed, now from `onChange` of `isPaletteVisible`.

## B50: Polish: global hotkey, menu bar badge and disk image

Decided by the maintainer:
- Global hotkey: Carbon `RegisterEventHotKey`, no new package and no Accessibility permission. It shows the main window, or hides the app when the main window is the key window (any other Beth window, such as the menu bar panel, brings the main window forward instead). It is off by default, because a global ⌥Space takes away the non-breaking space everywhere. Settings, General turns it on and offers ⌥ Space and ⇧⌘ Space instead of a free recorder. ⌃⌥ Space is not offered, because it is the macOS input source shortcut. A combination is reported as taken when an enabled macOS shortcut uses it (`CopySymbolicHotKeys`) or when exclusive registration (`kEventHotKeyExclusive`) fails. The event handler only handles its own hotkey id and passes other hotkey events on. The `KeyboardShortcuts` package from docs/PLAN.md is not used.
- Menu bar badge (`MenuBarBadge`, next to `MenuBarSeverity`, read inside `MenuBarLabel` so only the label redraws): the number of Inbox entries (the Inbox already contains the agents that need attention, so agents are not added again). It sits next to the icon, is hidden at 0 and shows "99+" above 99. The accessibility label says how many items need the user.
- Disk image: `make dmg` runs `scripts/makeDmg.sh`, which builds the universal app and makes `dist/Beth-<version>.dmg` with an Applications link (`hdiutil`, no dependency). The script refuses an app that is not universal (`lipo -archs`), also with `SKIP_BUILD=1`. The image itself is not signed or notarized; signing and notarization of the app stay as described in README. A Homebrew cask is not built, because it needs a hosted download URL.

## B51: Comments and mentions come from the task tools

A to-do for a task is a comment or mention on that task, shown on the task itself.

Decided by the maintainer (2026-11-26):
- Linear is no longer excluded from the Inbox. This lifts the Linear exclusion in B37. `InboxStore` still leaves Linear out of its new-issue baseline, because Linear reports new assignments through its own notifications (B34).
- Out of scope: T3 Code and other agent apps, and GitLab to-dos on the personal machine. GitLab to-dos would be a separate ticket.

Notes on tasks:
- `TaskNoteMerger` attaches notifications ("notes") to the matching work item (same project path and identifier, never a `.notification` item) as `WorkItemAttention`. A matched note without a reason is dropped. An unmatched note becomes a standalone `.notification` item when it has one, with its id kept in the attention so it can be marked later. An item is highlighted only when its attention has at least one reason.
- GitHub notifications are notes with ids `github-thread:<id>`. `comment`, `mention`, `team_mention` and `author` are a new comment, `assign` is newly assigned, and the rest has no reason. `assign` and `review_requested` never stand alone, because the assigned and review lists cover them. Reading notifications is optional: fine-grained tokens cannot use the notifications API, so a failure leaves the issues and pull requests loaded without notes. Beth never marks GitHub notifications read remotely. "Seen" stays local, and the mark-read button is shown only for Linear.
- Linear keeps its own notification path (B34).

Inbox:
- An issue with unseen attention is in the Inbox: newly assigned as "New assignments" (revision `assigned:<ids>`), otherwise a new comment as "Comments and mentions" (reason `newComment`, rank 4, revision `comment:<ids>`). A new notification id changes the revision, so an item marked Done comes back. A comment row opens the item instead of starting it. Pull and merge requests keep their reasons, and their revision gains the unseen ids.
- Standalone notifications from any source use the reason `notification` in a group named "Notifications".

Connections and menu bar (amends B39):
- Calendar counts as connected only when meeting reminders are on and calendar access is granted (`ConnectionProbes.calendarAccessGranted`).
- `MenuBarLayout` owns the menu bar order and its connection guards: agent summary, waiting agents, Inbox line, tasks, next meeting, today, timer, Slack, MCP widgets. Agents always come first.

## B52: Voice commands run through the palette

Voice step 1. When push-to-talk ends, Beth turns what was said into a ⌘K item instead of only showing it for copying.

Decided by the maintainer (2026-11-26):
- Approach: run a clear palette match, otherwise open the palette with the words. A palette that only fills in (press ↵ every time) was rejected as never hands-free. A separate voice grammar was rejected because it duplicates the palette and drifts from it. Voice uses the same items as ⌘K, so it follows connections automatically.
- Out of scope for this step: reply to an agent, typing into the terminal, spoken replies, timer commands, and German command words (palette titles are English, so German speech falls back to the palette).

How a transcript is matched (`VoiceCommandMatcher`, BethCore):
- The transcript goes through `ControlCharacterSanitizer.singleLine`. It is only ever used as a search query or shown, never run.
- Normalising: fold case and diacritics, punctuation becomes spaces, a leading "hey beth" or "beth" is dropped, and "please", "the", "a" and "an" are dropped anywhere. A leading "open" or "show" becomes "go to" when the rest names a visible section.
- A match is clear when the best item scores exact, title prefix or word prefix (`PaletteMatcher.bestMatch`) and no other item has that score. Ties, weak matches and empty text open the palette. Without a clear match the palette gets the original words, so Ask Claude receives them unchanged. With a clear match that must be confirmed, the palette gets the normalised words with that item selected.
- Runs at once: going to a section, jumping to an agent, opening a task in the browser, terminal actions except closing, refreshing tasks, Settings, MCP widget refresh. Start task, plugin commands and MCP tools also run, but they open their sheet, which is the confirm step.
- Never runs from voice (palette with the item selected instead): close terminal tab, Claude in a project (it starts an agent), toggle Dock icon, start voice input, Ask Claude.

App:
- Settings → Voice → "When you let go": Run commands (default) or Dictate only, which keeps the review-and-copy capsule.
- `VoiceCoordinator` puts the transcript in `AppModel.pendingVoiceCommand` and brings the main window forward. The main window builds the palette entries and runs or seeds the palette (`VoiceCommandRunner`). After a direct run the capsule shows the item's title for a moment.
- New palette item "Jump to waiting agent" when an agent waits. It jumps to the most urgent one (`AttentionOrder`: permission first, then the newest).

## B53: Voice typing into Beth's own fields

Voice step 2, typing instead of commands. Decided by the maintainer (2026-11-26):
- Only inside Beth. Typing into other apps would need the Accessibility permission and overlaps with macOS Dictation.
- When push-to-talk starts while Beth is in front and the cursor is in an editable text field or the terminal, that field is remembered (`VoiceTextTarget`). On release the transcript is typed there through `NSTextInputClient.insertText`, which Beth's SwiftTerm terminal and AppKit field editors both implement. No clipboard is used.
- The field is chosen at press time. If focus moved to another field or view before release, nothing is typed and the review capsule shows the text. For a field editor, "moved" means its delegate changed, because one field editor serves every field in a window.
- The text goes through `ControlCharacterSanitizer.singleLine`, so line breaks and control characters are removed and dictation never presses Return in the terminal.
- Typing happens with both "When you let go" settings. Without a focused field, Run commands runs a command (B52) and Dictate only shows the copy capsule (`VoiceRelease.route`).

## B54: Insights

Productivity suggestions from local work. Decided by the maintainer (2026-11-27):
- Off by default. Turning it off asks first, stops any scan and deletes `insights.json`.
- No invented scores or percentages. Every number is counted from data. Estimates are labelled "estimate".
- Local only. Nothing is uploaded and nothing is applied automatically. The only thing that leaves is the prompt of "Send to Claude", shown in full with folder and model and confirmed every time. The button is disabled when `SecretDetector` finds a secret-like value in it.

Reading files:
- `InsightPathPolicy` protects a path when any component matches, case-insensitive: `.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `id_*`, `*.keystore`, `.netrc`, `.npmrc`, `.pypirc`, `credentials*`, `*token*`, `*secret*`, `service-account*.json`, `kubeconfig`, `.leakcheck`, `.ssh`, `.aws`, `.gnupg`, `.kube`, `.git`, or the pair `.config/gh`.
- `InsightGuardedFileSystem` checks the policy before any call except listing the parent's names. It also checks where a symlink points, and refuses a link into a protected place. A protected entry is only counted, never stat'ed or opened. Tests use a spy that records every call.
- Scanned folders start empty. Nothing outside the chosen folders is read, except the Claude config folders (`.claude`, `.claude-*`) and the skills and sessions inside them. Finding those config folders lists the home folder's names only.
- Redaction uses `SecretDetector` (`InsightRedactor`): one line, secret-like words become `[hidden]`, at most 80 characters, also for paths. The `.leakcheck` file is not used, because AGENTS.md forbids reading it and it holds personal patterns.

Sources:
- Skills and Claude Code sessions: at most 2000 session files from the last 30 days, files over 20 MB skipped, skills at most 4 levels below a root.
- Git: repositories are found by a `.git` entry that is never opened, at depth 4, at most 200. Git runs only through `GitInvocation` with the same trust rule as Projects. An untrusted repository is skipped and counted. `git log` covers 30 days with no merges.
- Apps: names in `/Applications` and `~/Applications`, plus `brew list` through `CommandRunner`. A missing `brew` means no formulae, not an error. A static tool catalog (`InsightToolCatalog`) maps a signal to SwiftFormat, SwiftLint, watchexec or pre-commit. No web lookup. Apps only add to another insight.

Signals and windows: 7 days for prompts, failures and git fix-ups, 30 days for skill use and git history.
- Repeated prompts (cluster of 5 or more, token Jaccard 0.6): create a skill.
- A skill corrected 3 or more times in 30 days: adjust it. Overlapping skills (name Jaccard 0.5 or description Jaccard 0.6): one adjust insight per pair.
- An installed skill with no use in 30 days, when sessions are on and at least one was read: remove it.
- The same failing `make` or `swift` step 3 or more times in 7 days, or one error 5 or more times in a session: fix a recurring failure.
- Git: 3 or more fix-up commits of one kind in 7 days: automate a step. 2 or more reverts in 30 days, or one file in 3 or more fix commits in 30 days: fix a recurring failure.

Estimate: `round(count / weeks in window x minutes)`. Default minutes per occurrence: create a skill 3, adjust a skill 2, automate a step 3, fix a recurring failure 5, install an app 2. Remove a skill and overlap have no basis, so no estimate.

Follow-up: Done records the count of the 7 days before. On the first scan 7 or more days later, the same signal is counted over the 7 days after. After is lower than before: "Before N/week, after M/week". Otherwise "No change, consider adjusting."

Storage: `insights.json` in Beth's support folder, folder 0700, file 0600, atomic writes, versioned. A newer version or an unreadable file is left untouched, treated as empty, and saving is disabled. It holds counts, redacted labels and paths, dates and status. No raw prompt or answer text. The dates of each occurrence stay in memory for the follow-up and are not stored.

Schedule: Manual only (default), Daily, Weekly. Checked on launch and hourly while Beth runs. No notifications.

Not built:
- TMetric as a source. The integration reads only the running timer, no history, so there is nothing to weight savings with. No toggle. Revisit when history is readable.
- A command palette entry. The sidebar section is enough for now.

## B55: Releases on GitHub

- `.github/workflows/release.yml` runs on `v*` tags and by hand. It reuses `make dmg` and the `VERSION` stamping in `scripts/buildApp.sh`; there is no second packaging path. A tag that does not match `v` plus `VERSION` fails the run.
- A manual run is a dry run: it uploads the disk image and its SHA256 file as a workflow artifact (`actions/upload-artifact`, pinned by SHA) and creates no release. A tag run creates the release with the preinstalled `gh` CLI, so no third-party release action is needed.
- The workflow has `contents: write`, the only permission a release needs. Checkout is full depth because the build number is `git rev-list --count HEAD`.
- Signing and notarization run only when all five signing secrets are set. The certificate goes into a temporary keychain that is deleted at the end. Without the secrets the image is ad hoc signed, and the README tells users how to open it.
- Out of scope: Homebrew cask and automatic updates.

## B56: No throwing checked continuations

Swift 6.2 and 6.3 (up to 6.3.3, fixed in 6.4) can abort a debug build with `freed pointer was not the last allocation` when `withCheckedThrowingContinuation` runs inside an unstructured `Task` (swiftlang/swift#84793). The CI test job on macOS 26 hit it and the process died with signal 6.
- `withCheckedResultContinuation` (`CheckedResultContinuation.swift`) wraps `withCheckedContinuation` with a `Result` and rethrows it. It keeps the misuse checks and runs on the caller's actor.
- Code and tests use it instead of `withCheckedThrowingContinuation`. `ContinuationPolicyTests` fails when the throwing variant comes back.
- Revisit when CI runs Swift 6.4 or newer.

## B57: Process timeouts start at the call and blocking I/O stays off shared pools

CI runners spawn processes slowly, and a `swift test` run stalled for two minutes: process timers sat behind spawn work on the default dispatch queue, so a `sleep 5` finished before its 0.5 second watchdog ran.
- `ProcessExecution.begin` arms the watchdog when `run` is called, not after the spawn. The timeout therefore includes time spent waiting to launch, and a request that expired or was cancelled before its turn is never spawned.
- Launching runs on its own user-initiated queue, separate from the timers. `process.run()` no longer runs while the execution's lock is held, so a slow spawn cannot block `finish` or `cancel`.
- The stdin pipe is closed on every launch path.
- The connector and helper socket servers serve each connection on its own thread, because blocking reads on dispatch workers starve the pool that process timers use.

## B58: Bounded process concurrency, a connect timeout and a stderr drain

On a three-core runner the test process had about 150 child processes alive at once (`git`, `yes`, `sleep`), and every timer, debounce and watchdog in it fired late.
- `ProcessSlotGate` allows `max(8, 4 x cores)` live processes. A request holds a slot from launch until it finishes. A request that expired or was cancelled while waiting never spawns.
- `McpClientConfiguration.connectTimeout` bounds the handshake separately from `callTimeout`. It defaults to `callTimeout`.
- The stdio transport ends the output stream only after stderr has ended too, or after one second, so a failing server's stderr tail is complete.
- `LocalTasksStore.add` inserts at the sorted position instead of sorting the whole list.
- Tests: `waitUntil` counts its own 10 ms polls, so time the main actor spends on other tests does not count against it. The gateway tests use a frozen rate-limit clock. The descriptor check waits for other tests' pipes to close with the same bound. The real-process suites run `.serialized` with unchanged limits.

## B59: Full uninstall

- Settings → General → Uninstall… opens one "Are you sure?" sheet. Every item Beth found has a checkbox, all checked. Unchecked items stay. No second confirmation, no undo. A running Claude session (found by `OpenSessionDetector`) asks "A Claude session is still running. Continue?" first.
- The list comes from what the code writes, not a guess: `BethSupportPaths` and `ConflictBackupStore` (the Application Support folder), `HooksInstaller` (hooks in every `~/.claude*/settings.json`), `HelperInstaller` (the `~/.local/bin/beth` link, only when it points into a Beth.app), `SMAppService.mainApp` (launch at login), `UserDefaults.standard` (the preferences domain and plist), `URLSession` and SwiftUI windows (Caches, HTTPStorages, Saved Application State, only when present), the Info.plist privacy usage keys (`tccutil reset All`), and `scripts/createDevSigningIdentity.sh` (the "Beth Dev" certificate and key).
- Not listed: Logs (Beth never logs), containers (not sandboxed), the global hotkey (a Carbon registration that ends with the process; its setting is in preferences), and the notification permission (macOS offers no API to remove it).
- Kept on purpose: every Keychain item except "Beth Dev", every `*.beth-backup-*` file (the remover skips them, even inside a removed folder), and every shell profile. The sheet says the user removes Beth's `PATH` line from `~/.zprofile`.
- Hook removal reuses `HooksInstaller` remove, so it backs up settings.json and keeps the other hooks, as the Claude settings invariant requires.
- System effects (login item, Keychain certificate, `tccutil`, preferences domain, Trash) sit behind the `UninstallSystem` protocol. File removal takes the home folder as input, refuses paths outside it and never follows symbolic links. Tests run on temporary folders with a fake system; the real run is only checked in a throwaway macOS user.
- Beth ends with `exit(0)` after moving itself to the Trash, so no window state or preference is written back on quit. If an item fails, a sheet shows the failures first.

## B60: Process output is read through a dispatch source

`FileHandle.readabilityHandler = nil` does not wait for a callback that is already running. `ProcessExecution.finish()` closed the descriptor right after, so a late callback could call `availableData` on a closed descriptor and abort the process (`NSFileHandleOperationException`, bad file descriptor). `ProcessOutputReader` reads each pipe with a `DispatchSource`, and only its cancel handler closes the descriptor, so the close always runs after the last read. `ProcessCommandRunnerRaceTests` checks the pipe count right after its 3 second wait again, with no settle loop.

The pipe count is process-wide, so suites that start processes or open pipes would be counted too. `PipeUsageTrait` is a shared reader-writer lock: those suites take it shared (`.usesPipes`) and still run in parallel with each other, and the race suite takes it alone (`.countsPipes`), so nothing else holds a pipe while it counts. A new suite that starts real processes adds `.usesPipes`.

## B61: Fixes from the security and performance review

- Push sends an explicit refspec. Push reads `branch.<name>.remote` and `branch.<name>.merge` and runs `git push <remote> refs/heads/<branch>:refs/heads/<upstream>`. Push to origin runs `git push -u origin refs/heads/<branch>:refs/heads/<branch>`. An explicit refspec ignores `remote.*.push` (including `+` force refspecs), `push.default`, `branch.*.pushRemote` and `remote.pushDefault`, and git refuses to combine it with `remote.*.mirror`. The protected-branch check uses the same upstream and that remote's default branch. A branch with no upstream is refused with a hint to use Push to origin. `GitAction.push.arguments()` throws, so no code path can run a bare `git push`. The protected list stays a guard against mistakes (B23).
- The conflict resolver runs `add`, `rm` and `checkout --ours/--theirs` with `git --literal-pathspecs`, so a conflicted file named like pathspec magic (`:(exclude)x`) only ever means itself. It is not set for every write action: `git stash push --include-untracked` relies on pathspec magic internally and fails with `GIT_LITERAL_PATHSPECS=1`. `ConflictResolverService.safeUrl` refuses `.git` (any case), `.`, `..` and empty components anywhere in the path, not only first.
- The config probe also matches `submodule.*.update`, because `submodule.<name>.update=!cmd` runs a program on a recursive pull.
- The connector checks the bearer token as soon as the request headers are complete (`ConnectorSocketServer` `admits`, `ConnectorGateway.admitsHeaders`). A request without a valid token is answered with 401 without waiting up to 10 seconds for a body, so unauthenticated clients behind a tunnel cannot hold all 8 connection slots.
- `ControlCharacterSanitizer` also strips bidirectional controls (U+061C, U+200E, U+200F, U+202A to U+202E, U+2066 to U+2069), U+200B, U+2060, U+FEFF and U+2028/U+2029. U+200C and U+200D stay because scripts and emoji need them. This keeps approval notifications, helper output and task prompts from showing reordered text.
- `ProcessExecution` stops a process and fails with `CommandRunnerError.outputTooLarge` once stdout and stderr together pass 64 MiB.
- `McpLineBuffer.append` searches only the newly appended bytes and drops consumed lines once per call. Before, one long line fed byte by byte was quadratic and a 1 MiB SSE line could keep a core busy for minutes without hitting a timeout. `McpHttpTransport` hands the buffer chunks that end at a newline or at 16 KiB.
- `SessionIndexer` remembers transcripts older than the 30 day window and skips their `stat` for 5 minutes. Refreshes run on every hook event, so before this every refresh stat'ed every transcript ever written. A resumed old transcript shows up within 5 minutes; hook events still update its status before that.
- `HookEventReader` reads the lines appended between its last read and the rename when it rotates `events.tsv`.
- `McpStdioTransport` writes to the server's stdin on its own dispatch queue, so a server that stops reading cannot block the actor. `close()` terminates the server before it closes stdin while a write is still pending, so the write ends with an error instead of racing the close.
- Release workflow: the job runs in the `release` environment (add required reviewers in the repository settings), builds only commits that are on `main`, refuses to publish a tag release without the signing secrets, and compiles before the Developer ID certificate is imported (`SKIP_COMPILE=1` makes `buildApp.sh` reuse that build and only assemble and sign).
- `SECURITY.md` no longer claims `...ThisDeviceOnly` protection: the file-based login keychain ignores `kSecAttrAccessible`, and the data protection keychain needs a keychain-access-groups entitlement with a provisioning profile.

## B62: Beta tags publish unsigned prereleases

- A tag `v<version>-beta.<number>` (matching `VERSION`) publishes a GitHub prerelease named `Beth-<version>-beta.<number>.dmg`. It may ship ad hoc signed when the signing secrets are not set, so betas can be tested on other machines before a Developer ID certificate exists.
- A `v<version>` tag still refuses to publish without the signing secrets (B61). The beta number must be digits only, so the tag name written to the job environment cannot carry anything else.
- `Info.plist` keeps the plain `VERSION` (for example `0.1.0`); the beta suffix only names the tag, the release and the disk image.

## B63: Universal builds use the Swift Build build system

- `UNIVERSAL=1 buildApp.sh` runs `swift build --build-system swiftbuild --arch arm64 --arch x86_64`. With Swift 6.3 (the GitHub macOS 26 runner) the default build system hands a multi-architecture build to XCBuild, which fails on SwiftTerm's build plugin with "missing target with GUID 'PACKAGE-TARGET:SwiftTermBuildInfoPlugin@11'". Swift 6.4 already defaults to Swift Build.
- Building each architecture alone and joining them with `lipo` does not work either: the plugin tool is then built for x86_64 and cannot run on an arm64 host without Rosetta.
- CI builds the universal app on every pull request (`make universal` instead of `make app`), so a release build that does not compile fails before a tag is pushed.

## B64: Safe start resets the settings

- Beth froze on one Mac that had old settings, and stopped after they were reset. The cause is not known.
- Holding Option at launch, or the `--reset-settings` argument, copies the settings domain to `Application Support/Beth/settings-backups` and then removes it. It needs no working window, and the copy keeps the evidence for a diagnosis. Nothing is removed when the copy fails.
- Beth writes an empty `running` file at launch and removes it on a normal quit. When the file is still there at launch and no other copy runs, Beth asks before anything else loads. Keep settings is the default button. A person who is stuck cannot be expected to know about the Option key.
- A normal quit does not trigger the question, so a freeze that still lets Beth quit needs the Option key.
- The reset runs in `BethMain`, before `BethApp` is created, because the stored properties of `BethApp` already read settings.

## B65: Task labels, sorting and tooltips

Sources name priorities differently, so a user list of labels with other names maps them to one level. The list order is the priority order. Linear's priority field joins the match because it is not a label.

None of the three sources returns an assignment date in the list call. Beth records the date it first saw each task in `task-first-seen.json` instead of reading each task's history.

Tooltips go through one `tooltip` modifier so a single setting can turn them all off. The accessibility hint stays when they are off.

## B66: Editing tasks and the task assistant

Beth writes comments, descriptions and states only on the user's click. Description and status changes ask for confirmation first.

The task list holds a shortened description, so the editor loads the full text before editing. It reads the text again before saving and refuses when it changed, to avoid overwriting someone else's edit.

The assistant reuses the AI resolve invocation: headless Claude Code with no tools, hooks or MCP servers. It is off by default, shows the full prompt every time, refuses secret-like text and treats task text as data. Chats stay in memory only.

## B67: Silencing per section

Each section has three levels: on, silent and dead silent. Notifications are filtered at the point of delivery by their thread identifier, so new notification kinds in a section are covered. Remote connector approval requests are never silenced, since no reply means reject.

## B68: Ignoring projects

Ignored projects are stored as repository paths in `UserDefaults`, so the choice survives rescans and Beth writes nothing into the repository. A moved or renamed folder counts again.

Ignoring only changes the Projects list and its sidebar badge. Inbox, agents, tasks, the command palette and git still see every repository.

The ignored part starts collapsed and opens while searching, so a search match is never hidden.

## B69: One Dock icon rule and one Keychain prompt per launch

The cause of the freeze after quit and reopen is not proven. Two launch defects fit it and are fixed. A restored main window switched Beth to a regular app, and the application delegate could then switch it back to an accessory while the window was open. `ActivationPolicy.apply()` now derives the policy from the Dock icon setting and the open window count, and every caller uses it. A refused Keychain prompt was repeated on every later token check, so `VaultSecretStore` now remembers a refusal until the next save or delete. Other Keychain errors are retried.

## B70: First-run prompts ask before acting

Notification permission is requested once, at the first delivery (`NotificationService.ensureAuthorizationRequested`). Settings, General shows a notice while it is not asked or denied (`NotificationPermissionPolicy` in BethCore). The `beth` command offer moved from a modal alert to a dismissible main window banner, with the same `hasAskedToInstallBethCommand` key, set when the user answers. The first launch MCP scan no longer runs silently: a banner asks first (`McpDiscoveryStore.offerFirstLaunchScanIfNeeded`, `acceptScanOffer`, `declineScanOffer`), and the answer is kept under `mcpDiscoveryOfferAnswered`. The old `mcpDiscoveryScanned` key is still read, so existing users are not asked.

Why: Beth is public, and nothing should read other tools' config files or show a surprise system prompt without the user's say.

## B71: No model argument by default

Beth passed `claude-opus-5-5` on every launch. That overrode the user's Claude Code default and failed on plans without that model. Now Beth adds no `--model` unless the user chose one.

`ModelRole` has two roles with callers: `session` (terminal launches) and `background` (AI resolve, task assistant). The bulk and escalation roles had no callers and are removed. A per-role override is optional (nil means the Claude Code default). `ClaudeModel.isValidIdentifier` validates it, and it is passed as an argument array only.

Migration (`AppSettings+Models`): the legacy keys `modelId.advisor` and `modelId.worker` map to session and background. The old built-in defaults (Opus, Sonnet) become unset and other valid ids are kept. `modelId.bulk` and `modelId.escalation` are deleted. Stored invalid ids are ignored. The model table in `docs/PLAN.md` describes the original plan for building Beth, not what the app does.

## B72: The connector is generic

The Grok Bot connector (B43, B44, B46) is now the "Remote connector". The settings tab, notifications, setup text, uninstall list and task origin carry no product name.

`LocalTaskOrigin` is a struct with an optional client name (from `clientInfo.name` in `initialize`, control characters stripped, 40 characters at most, display only). It is kept per MCP session and passed to the `add_task` tool. Saved tasks with origin `grokBot`, or any unknown value, decode to the generic origin. New tasks encode the origin as `{"kind":"remoteConnector","clientName":...}`.

The settings keys of the connector are unchanged, and the settings tab enum case was renamed (it is not persisted). Approval prompts and safety checks are unchanged.

## B73: Terminal and editor apps are settings

Terminal and editor are `AgentPreferences` with auto-detection from lists of known bundle ids through `NSWorkspace` (`KnownApps`, `AppResolver`, injected `InstalledAppsProvider`). The lists are defaults only: "Choose app…" takes any `.app`. "Jump to pane" and the editor button are hidden unless they can work (`JumpContext`). The editor opens through `NSWorkspace` with the repository URL, with no `open` process.

Two switches stop the `ps` and `lsof` poll and the herdr poll (`SessionsStore.apply(SessionMonitoring)`). Hooks stay passive and no data is deleted. The herdr switch defaults to on only when herdr is found.

Why: Beth is public, and nobody should depend on Ghostty, herdr or Cursor.

## B74: Projects scan depth

A new setting, "Look this many folders deep" (1 to 3, default 1, key `projectScanDepth` in `ProjectPreferences`), lets layouts like `~/code/org/repo` work without changing the default.

`ProjectTreeWalker` walks level by level. A folder with `.git` is a repository and is not scanned further. Hidden folders and `node_modules`, `Pods`, `.build`, `build` and `vendor` are skipped. Symlinks are resolved with a visited set. A scan lists at most `ProjectScanOptions.defaultDirectoryCap` (2000) folders, so a huge tree cannot freeze Beth. Repositories with the same name get a parent-folder label (`ProjectNameLabels`), longer only if the parents also collide. Trust, approval and protected-branch rules are unchanged.

## B75: Start task finds the remote, the base branch and the branch name

Start task no longer assumes `origin` and `master`. `resolveRemote` picks the only remote, else the upstream remote of the current branch, else `origin`, else it fails with a typed error. `resolveDefaultBranch` reads the remote's HEAD, then `main`, then `master`, else it fails. `git remote show` is not used because it needs the network. `GitPreferences` can hold a per-repository override (remote, default branch), used only when it exists. There is no settings screen for it yet.

Branch names come from a validated template (`BranchNameTemplate`, placeholders `{type}`, `{id}`, `{slug}`). The default is the old output, and an invalid template falls back to the default. Slugs keep Unicode letters and digits. Push rules, protected branches and `GitInvocation` are unchanged.

## B76: The timer step needs a linked timer

Start task adds the timer step only when a timer is linked (`StartTaskSettings.hasTimer`, set from `TMetricStore.linkedAccount`), so users without one no longer see a failed step. The manual-add template uses neutral placeholders. The hint says Beth currently works with the TMetric MCP server, because the tool names are hard-coded (`TMetricTimer`) and the import only recognises servers that mention "tmetric". The stored key (`tmetricMcpServerId`) and the Keychain account (`integration.tmetric`) are unchanged. A generic mapping of time tracker tools is left for later.

## B77: The global hotkey is recorded

The hotkey is a recorded key code and modifier flags (keys `globalHotkeyKeyCode`, `globalHotkeyModifiers`, `globalHotkeyCleared`), not a fixed list of two choices. The old `globalHotkeyChoice` is read once to migrate and left in place. The hotkey stays off by default. When it is turned on with nothing recorded, the old default combination (⌥Space) is used.

Recording uses a first-responder `NSView` in the Settings window only, with no global or local event monitor, and the registered hotkey is ignored while recording. A new combination is registered before the old one is released, so a taken combination keeps the previous working hotkey. At least one of ⌘ ⌥ ⌃ is needed, and plain Esc cancels. Key names come from a static US table.

## B78: Finding the claude command and the config folders

`ClaudeLocator` uses the login shell PATH (`ExecutableSearchPath`) first, then fixed directories and version manager directories (nvm, fnm, volta, asdf, mise, bun, npm). The child PATH is the same list. `ClaudeLocation.locate()` delegates to it.

`SessionDiscovery` also takes Beth's own `CLAUDE_CONFIG_DIR` (only for the real home, so tests stay deterministic) and the config paths of running Claude processes. A folder must exist and hold `projects`, `plugins`, `settings.json` or `.claude.json`, so there is no arbitrary scanning. Discovery is read-only. Hook writes keep the inside-home, symlink, backup and ask rules, so a folder outside the home folder is listed but writes are refused. `parseConfigPath` reads up to the next ` KEY=` token, so paths with spaces work.

## B79: Task lists page through all results

Task lists page until the host says there are no more (GitHub `Link` header and GraphQL `pageInfo`, GitLab `X-Next-Page`, Linear `pageInfo` cursors). Requests stay sequential. A named ceiling, `TaskPaging.maxPages` (10 pages of 50), stops a runaway host and sets `TaskFetchResult.isTruncated`. A failed later page keeps the earlier pages and comes back as `TaskFetchResult.partialFailure`. A failed first page still throws.

`TaskClient.fetchAssigned()` is the entry point, and `TasksStore` now calls it. A truncated result keeps its items and shows one hint line (`truncatedCounts`). A partial failure keeps the items and sets the source to the failed state, like a failed refresh. `assignedItems()` stays and returns the items only.

## B80: Terminal colours and voice language

Terminal appearance and font size live in `DisplayPreferences` (keys `terminalAppearance`, `terminalFontSize`). Palettes and contrast checks are pure code in BethCore (`TerminalPalette`, `ColorContrast`), so the colours are tested. Bright black in the dark palette was lightened to pass 4.5:1. Terminals are restyled in place (font and colours only), so scrollback and the process are never touched.

Voice language is a locale (`SpeechLanguage`, key `voiceLocaleIdentifier`) chosen from `SFSpeechRecognizer.supportedLocales()`. The legacy `voiceLanguage` values map to en-US and de-DE and are migrated on first read. Voice commands still match English palette titles only. The settings say so, and no translated commands are claimed.

## B81: Push uses the resolved remote

`pushToOrigin` keeps its name and still defaults to `origin`, but the service resolves the remote with `resolveRemote` and refuses with the remote error when it is unclear. The protected-branch rules use the resolved remote's HEAD. Start task disables its Start button while `remoteProblem` is set.

## B82: UX review fixes

The main window toolbar has no Quit button: it was destructive with no confirm, and ⌘Q, the app menu and the menu bar panel remain. The menu bar footer is built from a list in rows of three, so no blank cell appears, and the voice control is a labelled button. General settings is split into General, Workspace and Notifications. Nothing about keys or behaviour changed, only where controls live. Uninstall stays last in General with a red header.

Top-of-window notices use one `OfferBanner` with `OfferBannerAction` primary and secondary actions, message left, buttons right, divider below. `tooltip(_:)` no longer adds an accessibility hint: `.help` already exposes the text to VoiceOver and the hint repeated the label. Turning tooltips off still empties `.help`.

The project list shows the ignore eye on hover or focus only, says "Ignored" in words, uses `.searchable`, shows a toolbar spinner during rescans, and uses primary text on the orange changed-file badge (`ChangedFilesBadge`) for contrast. Window minimum width is 980 so the detail pane keeps at least 400pt. Fixed point sizes became Dynamic Type styles or `@ScaledMetric`. The sidebar Projects badge still counts non-ignored projects, by request.

## B83: Voice replies, timer commands, German words and spoken alerts

Voice step 3 (HEN-382). Decided without the maintainer; change any of these on review.

- Reply to an agent: `VoiceReplyParser` (BethCore) runs before the palette matcher. Triggers: "reply to", "tell", "answer", "antworte (an)", "sag(e)". The agent is the text before a colon or comma. Without a separator, the longest run of spoken words that is a word prefix of a live session's title or project name is the agent, and the rest is the text. A bare "tell" or "reply" that matches no agent is not a reply, so "tell me about the build" still reaches the palette. "reply to" or "antworte an" with no match says so in the capsule. Several matches name the candidates and send nothing. The text keeps its original case and punctuation. Without a separator, one leading "to", "that", "dass" or "zu" is dropped ("tell app to skip that test" sends "skip that test").
- Safety: a reply never sends by itself. `AgentReplySheet` shows the agent, its project and the text; the Send button must be clicked (↵ is not the default, so a stray Return cannot send) and Esc cancels (content to a model is confirmed every time). Send checks that the session still has the same pane as when the sheet opened. `AgentReplyPolicy` refuses empty text, secret-like text (`SecretDetector`), text over 2 000 characters, text with line breaks or control characters, and text that starts with a dash so it can never look like an option. Delivery is `herdr agent prompt <pane> <text>` as an argument array through `HerdrClient`. Agents outside a herdr pane are not reply targets, so the capsule says no agent matches. Typing into Beth's own terminal tabs is not done here because those tabs are not matched to sessions yet.
- While the sheet is open, the voice capsule shows a confirm card with the agent and the full text. Confirm on the card or "confirm" sends through the sheet's Send; Cancel or Esc closes both. Return still does not send.
- Push-to-talk: any key pressed while the modifier is held drops that hold, so typing ⌥ characters runs nothing and drops the recording. To see the chord, Beth monitors `keyDown` events, in other apps too when Input Monitoring is allowed. The monitor exists only while the push-to-talk key is held, and the event is discarded: no key code or text is read or stored. A cancelled press or start never leaves the microphone open: `VoiceSession` and `SpeechCaptureRouter` each count generations and stop a capture that finishes starting after a cancel. The router lives in `BethCore` so this is tested.
- Advisor path: anything that is neither a command nor a reply already opens ⌘K with the words, where Ask Claude shows the prompt, folder and model and waits for ↵ or Esc (B52). No separate voice prompt screen was added.
- Timer: "Start timer" and "Stop timer" are palette items (`TimerPaletteEntries`) when a TMetric account is linked. Running one opens `TimerRequestSheet`, which is the confirm step: a note for start, a confirm for stop. They are in the "runs at once" class of B52 because the run only opens the sheet.
- German: `VoiceGermanWords` maps a short list of German command words to the English palette words and drops German articles, and only when the voice language is German. Palette titles stay English. The list is small on purpose; unknown German words fall back to the palette.
- Spoken alerts: `speaksAlerts` (default off). `SpokenAlert.phrase` builds "<title> agent is waiting" or "needs permission", with the title cut to 40 characters. They are spoken in English with `AVSpeechSynthesizer`, only when "Notify when an agent needs me" is on, the agents alert level allows it, it is not quiet hours and the microphone is not in use. The text is local; nothing leaves the Mac.

## B84: Inbox badge counts unseen items only

The Inbox badge could only grow: opening an item changed nothing, because only Done hid an entry and the badge counted every entry.

- Seen is a separate mark from Done. `InboxStore` keeps `seen[entryId] = revision` next to the triage records. Selecting a row, pressing ↵ or using "Mark all as read" sets it. The badge, the sidebar number and the menu bar line count only unseen entries. A seen entry stays in the list, dimmed. Done still removes it. A new revision (new activity) makes it unseen again. Marks are pruned after 30 days like the other marks.
- Selecting only sets the local mark. Opening (↵ or "Mark all as read") also marks GitHub notification threads read on GitHub with `PATCH /notifications/threads/{id}` (`GitHubClient+Notifications.swift`). The thread id must be plain digits. This is the only PATCH in the code host clients, so `NoMergeCallsTests` allows exactly one, in that file. If GitHub refuses (for example a fine-grained token cannot use notifications), the local mark stays, nothing is shown, and the batch stops after the first auth or rate-limit error.
- A GitHub notification whose issue or pull request is closed or merged is dropped. One GraphQL request per sync asks for the state of up to 50 subjects, with owner, name and number sent as variables. If that request fails the notifications are kept.
- A truncated or partly failed sync keeps items that were missing from it for at most one hour (`TasksStore.incompleteRetention`) after they were last returned. Before, they stayed until a complete sync, so an item resolved at the source could stay for good. A complete sync still drops them at once.
- Both limits listed here as not changed (polling only with a viewer, a failed `/notifications` call returning nothing) were fixed in B85.

## B85: Two-way read state and background checks

Reading an item in the service lowers the Inbox badge, and opening it in Beth marks it read in the service where the service has a read state.

- Slack mentions: a mention is dropped when the channel's `last_read` (from `conversations.info`) is at or past the mention's timestamp. The limit: a reply inside a thread has the channel cursor, not a thread cursor, so a thread mention can be hidden once the channel was read past it. If `conversations.info` fails (for example no `channels:read`), the mention stays. Conversations drop through `unread_count_display` as before.
- Slack marking: `conversations.mark` as a form POST (`SlackClient+ReadState.swift`), on open and "Mark all as read", never on selection. Beth first reads the cursor and does not call `conversations.mark` when the cursor is already past the timestamp. Slack has no compare-and-set, so a message read in Slack between that check and the call can still move the cursor back by the gap between them; this narrows the window, it does not close it. Several items in one channel send the newest timestamp once. Channel ids and timestamps are format-checked before they are sent. A mention is marked seen in `slack-seen.json` only after its channel was marked read, or when the scope is missing; on a rate limit, transport, auth or other error it stays unread. A missing scope (`im:write`, `mpim:write`, `channels:write` or `groups:write`) keeps the local mark and sets one grey note in the Slack list naming the scope. A batch skips the other channels of the same kind (`D`, `G` or `C`) after that error and stops on auth or rate-limit errors. Beth does not change token scopes.
- GitHub and Linear: opening any entry whose work item has unread notifications calls the client's `markNotificationsRead` (GitHub `PATCH /notifications/threads/{id}`, Linear `notificationMarkReadAll`). GitHub lists only unread threads, and Linear only unread notifications, so reading there removes the item at the next sync. GitLab has no read state.
- A failed `/notifications` call (GitHub) or unread query (Linear) sets `TaskFetchResult.notificationsFailed`. `TaskReconciler` then keeps the standalone notification items and the attention of fetched items for at most one hour after the last time notifications loaded. A source that never loaded notifications gets nothing invented. This replaces the flapping to zero.
- Background checks: `TasksStore` and `SlackStore` have `startBackgroundPolling()`, called at launch. They poll at the same intervals as before (5 minutes for tasks, 2 minutes for Slack) with or without a viewer. Side effect: new-assignment, new-comment and Slack notifications can now arrive while no window is open, as their settings already promised.

## B86: Search looks inside conversations, in memory only

Decided without the maintainer; change any of these on review. The Agents search field now also finds words said in a session. This keeps B20: no transcript text goes to disk.

- `SessionContentIndex` (an actor) keeps the text of every user prompt and every assistant text reply per transcript file, in memory only, and drops it when Beth quits. Entries are keyed by path, inode and size. A grown file is read from its saved offset, so only new bytes are parsed. A new inode or a smaller size starts that file again. A file unchanged since the last search is not opened. Files that leave the 30-day list (`SessionDiscovery`) are dropped from the index. Lines are read with `TranscriptLineScanner`, the same reader `TranscriptFileReader` now uses.
- The index is built on the first search and not at start, so Beth starts as fast as before and users who never search pay nothing. The first search shows a spinner while the index is built.
- Not searched: tool input and output, sidechain (sub-agent) lines, meta lines and noise such as local command output. Prompts, slash commands and replies are. A message is cut to 20 000 characters in the index. This keeps memory use in check and keeps pasted logs from drowning the results. Agents other than Claude Code are not read by Beth, so they are not searched.
- Matching: words are folded (case and diacritics) with `String.folding`. Every word must appear, either in the title, project, branch and config fields, or in some message of the session (not necessarily the same one). The folded text is searched as UTF-8 bytes with `memmem`. The snippet is cut from the original text of the best message (the one that has most of the missing words, earliest first) and is highlighted again with the same folding, so folded and original offsets never need to agree.
- Typing: `SessionSearchModel` waits 200 ms after the last key, runs the search on the actor (off the main thread) and ignores a result when a newer query started (a generation counter, plus task cancellation). While the content search runs, the list shows the instant title matches. The list shows the first 100 hits and says so.
- Opening a hit: the detail page reads the transcript file on demand with `TranscriptConversationReader` (the same message rules as the index, so message numbers agree) and scrolls to the match (`ConversationFocus` expands the section when a match arrives, and the scroll uses `scrollPosition(id:)` once the messages are loaded, with no timer). If the file is gone, it shows the snippet and a note. The command palette is unchanged.

## B87: Stop a running session

Decided without the maintainer; change any of these on review. The meaning of "stop" is: end the Claude process, keep the transcript, keep Resume in Beth working. It is not "press Esc".

- One path for every terminal. Beth's own tabs, other terminals and herdr panes all end up as a `claude` process in `ps`, so `SessionStopPlanner` finds the pid from a fresh process list and `SessionStopper` signals it. Beth's tabs do not carry a session id yet, so the tab itself is not closed: Claude exits and the tab stays as the login shell that `TerminalLaunch` already starts after Claude. No herdr close command is called, because none is wrapped or verified.
- Which process: a process started with `--resume` or `--session-id` belongs to that session. Without it, a process counts only when it is the only unresolved process with the same folder and config folder, and the session is the newest one there (the same rule as `OpenSessionMatcher`). Two matching processes, or none, refuse the stop (`StopUnavailableReason`) and the button is disabled with the reason. A stop never guesses.
- Safety before every signal: the pid is looked up again with `ps -p` (through `CommandRunner`). It must still be a `claude` command and its start time (from `etime`) must be within 3 seconds of the one planned. Otherwise nothing is signalled. A pid that vanished counts as stopped. Only the single pid is signalled, never a process group.
- Graceful, then forced: `SIGTERM`, then a check every 250 ms for 3 s, then a fresh identity check and `SIGKILL`, then 1 s more. Still alive after that is reported as a failure. A refused signal (`EPERM`) is reported with its own message.
- Testing: signals go through `ProcessSignaling` (`SystemProcessSignaler` calls `kill(2)`; tests inject a fake) and lookup through `ProcessLookup`. The wait is injectable, so tests never sleep or kill a real process. `kill(2)` starts no process, so the "processes start only through `CommandRunner`" rule is unchanged.
- A failed lookup is not "gone": `ProcessLookup` answers found, absent or failed. Only absent (or a different process) counts as stopped. If lookups fail after `SIGTERM`, Beth still sends `SIGKILL` as long as the last good lookup showed the same process, and then reports that it could not confirm the exit instead of reporting success. Without a good lookup before the first signal, nothing is sent.
- Confirmation: `SessionStopFlow` holds the pending request. Nothing is signalled until the confirm button of the dialog is used. After a stop, the session is marked closed in the hook table at once, so it shows as not running without waiting for the 120 s hook window; the next process refresh confirms it. A closed hook state stays closed: events that are older, equal or not `SessionStart` are ignored, so a replayed or late `Stop` or `PostToolUse` cannot bring a stopped session back, even with a herdr pane still open.

## B88: Focus auto-reply

While Focus is on, Beth answers each new one-to-one Slack message with a short note that you are focused, and reminds you of the people still waiting every time your TMetric task switches.

- Switch: `focusAutoReplyEnabled` (default off). Turning it on stores `focusStartedAt`; only messages newer than that can trigger a reply. Turning it off stops new replies; pending entries stay until you reply.
- Sending: `chat.postMessage` as a JSON POST (`SlackClient+DirectMessages.swift`) with your user token, because a bot token cannot post into a conversation between two people. It needs the user scope `chat:write`. On `missing_scope` Beth sends nothing more, shows "Focus auto-reply needs the Slack chat:write scope." and waits for "Check again" or a token change. A rate limit pauses sending for the `Retry-After` time. Another failure creates no pending entry and pauses that conversation for 5 minutes. After a transport error, a message that already carries the attempted text is adopted instead of sending a second time.
- Who gets a reply: a message in a one-to-one conversation (`users.conversations` with `types=im`, id starts with `D`) from the other person, not Slackbot, not a self message, with no `bot_id`, `app_id` or `subtype`. The scan is stateless: the first such message after your last own message in that conversation (the auto-reply counts as yours) is the trigger. At most one reply per conversation per Focus session (B116). Slack's `file_share` and thread subtypes are skipped on purpose, as the brief says any subtype.
- Reply text: names the running TMetric task and its start time (local `HH:mm`), or is generic when no timer runs, TMetric is not linked or its last read failed. The task name goes through `ControlCharacterSanitizer`, is cut to 80 characters and Slack-escaped. The name in the greeting is the first word of your Slack real name; without one the text uses the chosen pronoun, "they're" by default. The default is they / them, so Beth does not guess the user's gender; "him" and "her" are choices in Settings. This replaces the earlier fixed "him".
- Pending: `focus-pending.json` in Beth's Application Support folder (0600, folder 0700) holds channel id, incoming and reply timestamps, sender id and name, creation time and last reminder time, plus `focusStartedAt` and the team id for links. No message text is written to disk or logs; the sent text exists in memory only until the entry is made. Entries leave only when `conversations.history` shows a message from you newer than the incoming one that is not the auto-reply. Opening the conversation in Slack does not clear it. Inbox entries (`InboxReason.focusPending`) are never marked seen, done or snoozed.
- Switch detection: `FocusSwitchDetector` compares the previous and the new reading. The first reading after launch or after Focus turns on is a baseline. A different task name or start time, stopped to running, and running to stopped are switches. A failed TMetric read keeps the previous state. `TMetricStore` reports every refresh through `onTimerReading`.
- Reminder: on a switch Beth re-checks replies, then, if people still wait, speaks "You're switching tasks. You haven't replied to <names> on Slack." (at most 5 names, then "and N others") and shows a banner. It is spoken only when "Speak Focus reminders" is on (independent of "Read agent alerts aloud", see B89) and quiet hours and the microphone allow it; the banner and Inbox entries show either way. "I'll get to it later" hides the banner until the next switch; the Inbox entries stay.
- Polling: while Focus is on, or while entries are pending, `FocusStore` checks Slack every 60 s (120 s when only entries are pending) and `TMetricStore.startBackgroundPolling()` reads the timer every 60 s, with no window open. With Focus off and nothing pending, no extra polling runs. One check reads `conversations.history` for the 30 most recently updated one-to-one conversations from `focusStartedAt`, four at a time.
- Unread bubble: Beth assumes that posting does not change your read position in Slack (third-party reports, not documented). It does not call `conversations.mark` backwards. If a live test shows otherwise, add that behind this same path with `im:write`.
- Not changed: B36 token rules (Bearer header, never in a URL, hardened transport), message text in memory only, and the security invariants.

## B89: Performance and accessibility review fixes

- TMetric keeps its MCP process: `McpClientConfiguration.polling(every:clientVersion:)` sets the idle timeout to three times the poll interval (180 s for the 60 s poll), so the stdio process is no longer stopped right before each poll.
- Focus polling: `FocusStore` remembers per chat the `updated` time and the newest message it saw (memory only). A chat is fetched again only when `updated` moved, or after 10 minutes as a safety net in case Slack does not move `updated`. Messages are fetched from the later of the Focus start and the last seen message. A chat whose reply failed is not marked scanned. At most 50 waiting entries are kept (oldest dropped). While `rateLimitedUntil` is in the future no Slack read is made. `SlackClientFactory` is a class and reuses one `SlackClient` per token, so the user-name cache survives polls.
- Dismissing a waiting entry stores the incoming timestamp per chat in `focus-pending.json` (`dismissedThrough`, ids and timestamps only, at most 200 chats), so a restart does not answer the same message again.
- Scope check: `auth.test` already runs for the Focus context; `SlackAccount.grantedScopes` reads its `x-oauth-scopes` header. A known list without `chat:write` blocks sending with the existing scope message. No header means unknown, and the send error path stays the fallback.
- Calendar: `CalendarEventSource` is `Sendable` and returns one `CalendarSnapshot` asynchronously. `EventKitCalendarSource` keeps its `EKEventStore` inside the actor `EventKitGateway`, so access request and event fetch never touch the store from two threads at once and run off the main actor. `CalendarStore` also runs refreshes one at a time. Change notifications are debounced by 400 ms and an older fetch never overwrites a newer one.
- Session search keeps at most 64 MB of indexed text (least recently used files go first, a single larger file is not kept), stops after 200 hits, and `SessionSearchModel` clears the index when the query is empty.
- Focus reminders speak in the voice language chosen in Settings → Voice. The phrase itself is English, so a non-English voice reads English words; a translated phrase is a later step. "Speak Focus reminders" (default on) is independent of "Read agent alerts aloud", as requested.
- The reply pronoun defaults to "them" (see B88). "Include task name" (default off) adds the task and time.

## B90: Insights workflow scenarios across AI tools

Insights reads local AI sessions from four tools and suggests four kinds of workflow change. Everything stays on the Mac, behind the same master switch, the same protected-name list, the same redaction and the same 7-day follow-up.

- Sources, all under the existing "sessions" switch and the 30-day, 2000-file and per-file 20 MB limits, plus a 256 MB total read budget per scan. Each tool is skipped when its folder is missing.
  - Claude Code: `projects/*/*.jsonl` in each Claude config folder (unchanged).
  - Cursor: `~/.cursor/projects/<project>/agent-transcripts/<id>/<id>.jsonl`. User text only (the `<user_query>` wrapper is removed); the logs have no timestamps and no tool results, so the file date is used and no failures are seen.
  - Codex: `~/.codex/sessions/YYYY/MM/DD/*.jsonl`. `user_message` events, plus shell calls whose output has a non-zero `exit_code`.
  - T3 Code: user-created messages from `orchestration_v2_projection_messages` in `~/.t3/userdata/statev2.sqlite`, opened read-only with the system `SQLite3` module (no new dependency) after `InsightGuardedFileSystem.readablePath` allowed the path. One query with a fixed row limit (5000) and text cut to 600 characters. Messages of agents and notifications are left out. A T3 message that has the same first 40 words as a prompt of another tool within 5 minutes is dropped as an echo, because T3 Code drives Claude Code and Codex and their logs already hold it.
- Every file read, directory listing and the T3 database open go through `InsightGuardedFileSystem`, so the protected-name list applies before anything is opened. Prompt text is cut when parsed (600 characters) for new readers and lives in memory only.
- Each parsed session carries its `InsightSessionTool`; evidence carries the sorted tool list (decoded as empty from older files) and the text is "Seen N times across A and B in D days". No scores and no percentages.
- Detectors are pure functions of `InsightAnalysisInput` and share one recount path: a key encodes normalized words, and the same function that detects a scenario recounts it from the key. That is why the 7-day follow-up works for tracked keys even when the scenario no longer qualifies.
  - `workflow`: two prompts in a row (first 4 words each, at least 2 content tokens each, not similar to each other), clustered at Jaccard 0.6, in at least 3 sessions. Count is sessions.
  - `correction`: a rule extracted from "don't/never/stop …", "use X instead", "instead of …", leading "no," or "I said". A polarity word (`avoid`, `prefer`, `fix`) is part of the key so opposite advice does not merge. At least 3 times in at least 2 sessions.
  - `guardrail`: the existing `InsightCommandFailure` (make, swift build/test) at least 3 times in at least 2 sessions. "Stalled" means 3 or more failures in one session. It replaces the older `fixRecurringFailure` suggestion with the same label and step. A failure in one session only still gives the older suggestion.
  - `routine`: a prompt cluster with a check word (review, audit, check, status, summarize, report, triage, inspect, verify, scan, standup, health) on at least 3 UTC days spanning at least 7 days.
- Dedup: priority correction, routine, workflow. A lower item is dropped when one of its prompt token sets overlaps a kept one by at least 70% of the smaller set. The same rule drops a `createSkill` prompt suggestion that the new kinds already cover.
- Titles, examples and keys use the normalized words of the prompt (lowercase letters, secret-like words and paths removed), never the raw text, and still go through `InsightRedactor` before they are stored.
- Estimates: the same constant table, with new entries per occurrence: workflow 4 min, correction 1 min, guardrail 5 min, routine 8 min. They are guesses, shown as "~N min/week, estimate".
- Keys are never cut at 80 characters: `InsightRedactor.redactKey` hides secrets like `redact` but cuts only at 400 characters, because a cut key breaks recounting. Titles and examples keep the 80-character cut. Older stored keys longer than 80 characters get a new id on the next scan.
- Failure handling for T3 Code: the database opens with `file:<path>?mode=ro` (no `immutable`, because the live database uses WAL) and `PRAGMA query_only = ON`; the cutoff is a bound parameter. `SQLITE_BUSY` and `SQLITE_LOCKED` get a busy timeout plus 2 retries before the first row; then the scan result lists "T3 Code (database busy)" or "(database not readable)" and the header shows "Could not read: …". T3 text counts against the same 256 MB budget, and each file's size is checked before it is read. The row loop stops when the task is cancelled.
- Not done: the two-step workflow window misses longer sequences; failing commands in Cursor and T3 Code are not visible; days are UTC; the T3 legacy table `projection_thread_messages` is not read.

## B91: Focus auto-reply privacy defaults and external chats

- "Include task name" is off by default. The reply then says only that the owner is focused. The task name and start time are shared only after the owner turns the switch on.
- Slack Connect chats are never answered. A one-to-one chat counts as external when `users.conversations` marks it with `is_ext_shared` or `is_shared`, when its `context_team_id` differs from the `auth.test` team, or when `users.info` for the other person says `is_stranger` or gives another `team_id`. Slack does not promise `is_ext_shared` on every IM object, so the user lookup is the fallback. The result is cached per user for the session.
- If the user lookup fails (for example without `users:read`), Beth uses the list flags alone and keeps Focus working. Enterprise Grid colleagues in another workspace of the same organization also count as external. That is the safe side: they get no auto-reply.
- `InsightRedactor` hides `NAME=value` and `NAME:value` pairs with a secret-like name (quoted values included), the credential after `Bearer`, `Basic` or `Token`, and secrets next to punctuation. Basic credentials count when they decode from base64 to `user:password`. Error lines are redacted before digits become `N`.

## B92: Insights Privacy Guard (local PII masking)

Insights titles, keys and examples go through `InsightRedactor`. Secret hiding (`hidingSecrets`) always runs first and has no switch. Then `InsightPIIRedactor` masks personal data. Everything is local and deterministic; the only model is Apple's built-in `NLTagger`, so there is no download and no network call.

- Detectors are pure functions that return ranges. One resolver picks non-overlapping matches by priority (deny term, email, IBAN, card, SSN, IP address, phone, person, place), then by length. Placeholders are `<KIND_N>` and `InsightRedactionSession` numbers each distinct value per kind. A session also skips numbers already present in the text, so redacting twice never reuses a number.
- Strictness over recall: cards need a known issuer prefix, a valid length and Luhn. IBANs need a known country, its exact length and mod-97. SSNs need dashes and a valid area, group and serial. Phones need `+` and 8 to 15 digits, or a US format with valid area and exchange digits. IPv4 skips octets with leading zeros, five-part numbers, loopback, `0.x` and a preceding version word (`v`, `version`, `release`, `build`, ...). IPv6 must parse with `Network.IPv6Address`, contain a digit, not mix cases, and not be `::` or `::1`. Four-part versions without a version word, such as `1.2.3.4`, are still masked because they cannot be told from an address.
- Names: `NLTagger` `.nameType` with the language set from `NLLanguageRecognizer` (default English), because short text often gets no tags when the tagger detects the language itself. A name is kept only if every word starts with a capital letter, has a lowercase letter and no digit, is not a keyword or tool name, and its surrounding word has no code characters, `::`, `->`, camelCase or `x.y`. Lowercase-only text is not scanned, which also keeps the normalized prompt words fast.
- Deny terms always mask (whole words, ignoring case), also with the switches off. Allow terms skip only PII and name matches, by exact whole-value match ignoring case. Deny wins over allow. Allow is applied after secret hiding, so it cannot show a secret.
- Keys are redacted with a fresh session per call, so the same input always gives the same `signalKey` and id. Title and examples of one insight share a session.
- Settings live in `InsightsSettings` (keys `insightsPIIRedactionEnabled`, `insightsNameRedactionEnabled`, `insightsPrivacyDenyTerms`, `insightsPrivacyAllowTerms`), at most 200 terms of at most 80 characters per list. Redaction reads the static `InsightPrivacyGuard.current` because the redactor is called from many static places. It is set when the settings section changes and at the start of a scan and before stored insights are sanitized. Deny and allow terms are user words, not secrets, so they are kept in `UserDefaults`.
- Text is cut after masking, and a half placeholder at the cut is dropped.
- Not done: images and binary content are not scanned; national phone numbers without `+` are not found; SSNs without dashes are not found; older stored insights are not masked again until the next scan produces them.
- Deny terms inside a larger match: a deny term that overlaps an email, IBAN, card, SSN, IP address, phone or name masks the whole span with the placeholder of that entity, never just the term, so `john.doe@example.com` with deny `example` becomes `<EMAIL_ADDRESS_1>`. A deny term that only partly overlaps a match extends the mask to the union of both. Deny terms with no overlap become `<DENY_N>`.
- Reserved numbers: numbers read from placeholders already in the text are ignored above 1,000,000, so text from outside cannot overflow the counter.
- Key stability and identity: an insight id is a hash of kind and the masked `signalKey`, and the key is masked with its own session, so it is the same for the same input and holds no raw personal data. Two signals that differ only in a masked value (two different emails, two IP addresses) get the same key and merge into one insight; that is accepted, because the placeholders keep the structure and a raw value must never reach a persisted id. Changing a Privacy Guard setting changes how keys are masked, so the next scan creates new ids; the older insights stay until they are dismissed or removed and the 7-day follow-up of an old id counts as not seen. Keys are not kept raw, to keep one rule: persisted data never holds the unmasked value.
- Host words: the IPv4 version-word guard only lists words that name a product or a release (`version`, `ver`, `release`, `build`, `swift`, `python`, `ruby`, `java`, `ios`, `macos`, `xcode`, `rev`, `revision`) and `v` directly before the number. Words that often precede a host (`node`, `api`, `tag`, `go`) are not in it, so those addresses are masked.
- Names: lowercase particles (`van`, `de`, `der`, ...) and single capital initials are allowed inside a name, a leading `Mc`, `Mac`, `De`, `Di`, `Da`, `Du`, `Le`, `La`, `Van`, `Von` or `Fitz` is not treated as camelCase code, and two name matches separated only by initials (`John F. Smith`) become one person. IBANs are found in lower case too, since the checksum and country length decide.
- Name language: when `NLLanguageRecognizer` finds a language the name model does not support (for example Dutch), English is used, so `Pieter van der Berg` is found. A lowercase particle run directly before a found person (`van der` before `Berg`) joins the name. Overlapping deny terms (`foo bar`, `bar baz`) merge into one span before they are matched against other entities.

## B93: Review fixes: Inbox default, Focus reply text, Settings groups

- Beth opens on the Inbox, and the sidebar lists the sections in the order of their shortcuts (⌘1 to ⌘0). If the selected section disappears, Beth falls back to the Inbox. The Inbox is the attention list (B37), so it is the right first screen; Agents stays at ⌘1.
- Time and Insights have no selectable items, so they use a two-column layout (sidebar and one wide pane) instead of an empty third column. Switching to one of them swaps the split view; the selection lives in `AppModel`, so nothing is lost.
- Focus reply text: the default text no longer says "currently focused right now" or splices commas, and the pronoun is a setting (They / them by default, He / him, She / her; superseded by B100: only him and her remain). The user can replace the whole sentence with `{subject}`, `{object}` and `{activity}`. Template and values are escaped for Slack once, placeholders are filled in one pass so a value cannot inject a placeholder, and the text is one line of at most 500 characters. The start time uses the Mac's locale. Existing users who saw "he" now see "they" until they choose a pronoun.
- Settings groups: Start task options moved from Accounts to Tasks, the editor picker from Agents to Workspace, and the AI resolve and Ask Claude switches both sit under Models, "AI features". Focus stays under Notifications with Slack notifications. The tab order is General, Accounts, Tasks, Workspace, Agents, Models, Notifications, Calendar, Voice, Insights, Remote connector.
- The `S` key no longer starts a task from the task detail, because a bare key stole typing in text fields and the terminal. `S` still works in the list.
- On the Inbox, `T` asks before it stops a running timer, and rows waiting for your reply ignore every key except `E`.
- The menu bar icon is a monochrome template image when nothing needs the user. Attention levels stay coloured and get their own center shape (check, diamond, triangle), so colour is never the only cue.
- Voice and the other coordinators get their "open main window" action once at startup, so voice works before the menu bar panel is first opened.
- The `Process()` allowlist in the security invariants no longer lists `ProjectActionsView.swift`, which starts no process.

## B94: In-app updates with Stable and Beta channels

Beth checks GitHub Releases for a newer version and can install it. The user picks the Stable or the Beta channel.

Research (December 2026) and the options:

- Sparkle 2 is the standard answer. Rejected for now: it is a binary framework that must be embedded and re-signed inside-out by `buildApp.sh` (no Xcode project here); with the hardened runtime, library validation stops an ad-hoc signed app from loading it unless `disable-library-validation` is added, and local and beta builds are ad hoc signed; it needs an appcast file generated and hosted (channels are `sparkle:channel` tags in it); and a new dependency needs an entry here. A custom updater needs none of that.
- Releases already live on GitHub Releases, and beta tags are already prereleases. The REST list (`/repos/<owner>/<repo>/releases`) carries the prerelease flag, so the channel needs no extra file: Stable keeps non-prereleases, Beta keeps all, and the highest version above the running one wins. Unauthenticated calls are limited to 60 per hour per address; Beth makes one a day.
- Authenticity: a checksum next to the file proves nothing if the release is replaced. Apple signing cannot be the check either, because ad hoc builds have no team. So each disk image gets an Ed25519 signature (`.dmg.sig`, base64) made in the release workflow with a private key kept as the secret `UPDATE_SIGNING_KEY`. The public key is built into the app (`BethUpdatePublicKey`). CryptoKit is part of macOS, so there is no dependency. A build without a public key, or a release without `.sig`, can only open the release page.

How it works:

- Version: `AppVersion` follows Semantic Versioning order (`0.1.0-beta.2 < 0.1.0-beta.10 < 0.1.0`). `VERSION` does not change between betas, so the build gets `BethReleaseLabel` (from `RELEASE_LABEL`, the tag without `v`) and the updater reads that first. Beta users start on the Beta channel. A switch to Stable never downgrades.
- Asset names and URLs are fixed: `Beth-<version>.dmg` and `Beth-<version>.dmg.sig` under `https://github.com/<repository>/releases/download/<tag>/`. Anything else is ignored. Requests and redirects may only go to the GitHub hosts in `UpdateHostPolicy` over HTTPS; downloads stop at 300 MB; the release list is read from `api.github.com` only.
- Install: verify the signature, mount the image read-only with `hdiutil` (through `CommandRunner`, argument arrays), copy `Beth.app` with `ditto`, run `codesign --verify --strict --deep`, check bundle identifier and release label, detach. Then move the running app to `Application Support/Beth/updates/previous` and the new app into its place; if the second move fails the old app moves back. A move keeps the running process valid. No shell and no new process type are needed. A target in a read-only folder or in App Translocation is refused with a message.
- Relaunch: shut down the servers, finish the run marker, start a new instance with `NSWorkspace.openApplication`, exit. With "Download and install updates automatically" the verified app waits in the staging folder and is moved in during `applicationWillTerminate`. Staging is cleared at every start.
- Defaults (installing is on since B132): checking is on and installing is off. A check sends no personal data (only the address and `Beth-Updater/<version>` as User-Agent), unlike the content that B-decisions keep behind a confirmation. Installing replaces the app, so the user opts in. The notification for a new version is sent once per version and honors quiet hours.
- Not done: delta updates, rollback in the UI (the previous app stays in `updates/previous`), checks on a schedule while Beth is closed, and release notes inside the banner. The signing key cannot be rotated from inside an old build.

## B95: Resilience core types

First step of the resilience rollout: pure types in `BethCore/Resilience`. Nothing in the app uses them yet.

- `CircuitBreaker` waits 30 seconds, 2, 10 and 30 minutes. Five transient failures open it, a permanent one opens it at once, and only a success closes it. A rate limit moves up the ladder but does not count towards the five, because the server is up and said when to return.
- `LaunchJournal` keeps the last 8 launches in `launch-journal.json`, written like `custom-accounts.json`. It is diagnostic data, so an unreadable file is replaced at the next launch instead of blocking it.
- `LaunchVerdict.decide` takes the records from before the current `beginLaunch`. Only crash reports from the last launch count, and none after a clean exit. A longer streak keeps the breadcrumbed feature of every failed start quarantined.
- `ErrorReport` removes control characters before it looks for secrets, so invisible characters cannot hide one, and empties any field that `SecretDetector` flags. `SecretDetector` does not find short plain passwords, so callers must not put credentials into errors.

## B96: Bounded quit, swap install and release-build tests

- Quit and relaunch give the server shutdown 2.5 seconds (`ServerShutdown`). Then every MCP stdio child still running gets SIGTERM and, after 300 ms, SIGKILL. A hung server cannot keep Beth open. `McpChildProcesses` holds the child process ids, so a server that is still connecting is covered too. Only the direct child is signalled, not its own children.
- `McpStdioTransport.close` no longer waits without limit for a blocked write. A child that ignores SIGTERM is killed, and if something else still holds the pipe, the write end is left open.
- The install step replaces the B94 two-move order. The new app is first placed next to the old one as `.Beth-incoming.app`, then both are exchanged with `renamex_np(RENAME_SWAP)`, which is atomic, so the app path is never empty. Volumes without swap support use `FileManager.replaceItemAt`. The old app then moves to `updates/previous`.
- CI runs `make test-release`. Its first run showed that Focus auto-reply never sent in optimised builds: `fetchMessages` filled a captured array from inside `withTaskGroup` and got it back empty (seen with Swift 6.4.4). The task group now returns its results. `VoiceSessionTests` waits for the state instead of a fixed number of yields.

## B97: Safe Mode and startup crash-loop guard

- `LaunchJournal` replaces the run marker. A leftover `running` file becomes one unclean record, then is deleted. The blocking question before the menu bar is gone, so a crash loop can never hide the app.
- Safe Mode keeps updates, sessions, projects, helper, terminal and hotkey. Minimal Mode keeps updates and terminal. Updates stay on in both, so a fixed build can still arrive. A quarantined feature is paused in every mode. `--safe-mode` or Shift raises a normal start to Safe Mode and never weakens Minimal Mode.
- `StartupSequence` lives in `BethCore` so it can be tested. It writes the breadcrumb before each step. The app lists the steps in `StartupSequence+Beth.swift`.
- Store `init`s no longer read files or the Keychain. Each store has `load()`, and every write loads first, so a paused feature cannot overwrite saved data. Local data (accounts, inbox triage, local tasks) loads before the steps and is never paused.
- Paused Slack, Focus, Tasks and TMetric also get no client, because open views start polling on their own.
- A second running copy writes nothing to the journal, unless the other copy has already marked a clean exit (relaunch).
- Logout and shutdown count as a clean exit. If the user cancels the logout, a later crash of that run is not counted.
- Crash reports are read for display only (B98). Launch quarantine passes none to `LaunchVerdict`, so it relies on the breadcrumb alone.

## B98: Local crash reports

- Beth reads `Beth-*.ips` in `~/Library/Logs/DiagnosticReports` and its `Retired` folder. Nothing is uploaded. Files older than the oldest launch journal record, or 30 days when the journal is empty, are ignored, and a file that cannot be read or parsed is skipped.
- `IpsParser` sanitizes before it returns, so no unsanitized text reaches a `CrashSummary`. Only named fields are read, which leaves out host, model and reporter identifiers. `SecretDetector` checks symbol paths such as `Type.method` part by part, because whole Swift symbols often look like random tokens.
- The frames are those of the faulting thread. A report with `lastExceptionBacktrace` uses that instead, because the faulting thread of an uncaught exception only shows the abort. The feature is found in the whole backtrace (up to 512 frames), and only the first 12 frames are kept for display.
- A timestamp that does not parse (other fractional digits, none, or missing) falls back to the file's modification time, so a valid report is not lost. A report is still skipped when its body has no exception.
- Quarantine in `LaunchVerdict` still does not read these reports. Wiring them in is a later step.
- `NSApplicationCrashOnExceptions` is registered as a default, so AppKit ends the app on an Objective-C exception instead of carrying on half broken. The next launch counts as a failed start (B97).
- The main window shows the newest unseen report once. `crash-reports-seen.json` keeps the last 200 incident ids.

## B99: Feature supervisor and supervised polling

- `FeatureSupervisor` (`BethCore`) is the one place that knows the health of each feature. It reads Safe Mode and quarantine from `StartupSequence` and keeps the runtime faults (`retrying`, `faulted`, user pause) itself. `health(of:)` gives Safe Mode and quarantine first, so a paused feature never shows as running. `isAllowed` is false for `faulted` and `paused`, and true for `running` and `retrying`.
- The supervisor owns one `CircuitBreaker` per feature. The poller and a manual action feed the same breaker, so five transient failures from any mix of them open it. A permanent failure opens it at once. A rate limit never opens it, because the server is up and said when to return. `report` returns the `BreakerDecision`. `reportSuccess` resets the breaker but never clears `faulted` or a user pause: only `resume` does, so a feature that is stopped on purpose is not restarted by an unrelated success.
- `resume` clears the fault, resets the breaker, calls `StartupSequence.resume` for features Safe Mode paused, then calls the handler the feature registered. `SafeModeBanner` and Settings → Diagnostics both call it, so there is one resume path.
- `perform` is the boundary for buttons. It catches, records an `ErrorReport` and never rethrows. `CancellationError` is not a failure. It uses `do/catch`, not `try?`, so no error is lost.
- `SupervisedPoller` replaces the hand-written loop. The loop does not hold the poller, so a dropped poller cancels it. Starting twice never runs two loops, and a finished loop is only cleared by the run that started it. After a fault the loop ends and calls the operation no more. The poller restarts on `resume` only when it was started and not stopped, so a closed view is not restarted. `sleep` is injected, so tests need no real waiting.
- `PollerConfiguration` has no policy value. `CircuitBreaker` has a fixed ladder (30 s, 2 min, 10 min, 30 min, five transient failures) and nothing to configure yet.
- `SlackError` is a `ClassifiedError`. A rejected token, a missing scope and a missing token are permanent. A rate limit keeps the server delay. Everything else is transient. `SlackClient` already turns HTTP 401 and Slack's auth error codes (`invalid_auth`, `token_revoked` and the like) into `unauthorized`, so the other HTTP statuses (for example a 403 or 5xx from a proxy or an outage) do not show that the token is bad. Beth retries them, and only repeated failures stop Slack.
- `SlackStore.refresh()` stays for the buttons and goes through `perform`. On a faulted Slack it resumes first, so the Refresh button also works as Retry. `SlackStore.state` still holds the text Slack's views show. `FeatureHealth` is the shared layer on top.
- A faulted feature shows a banner in its list and one row in the menu bar panel, instead of its data. Stale data is not shown there. The row gives Retry, Copy report and Open settings. The report is cleaned by `ErrorReport` before it is copied.
- The other ten polling loops move in the next step. The lint rule against `while !Task.isCancelled` comes with that step.
- Diagnostics lists the features that have a supervisor (only Slack so far) and any feature that is not running, such as one Safe Mode paused. The other parts are not listed as "Running", because nothing watches them yet.
- A skipped overlapping refresh throws `OperationSkipped`. The poller and `perform` ignore it, so it neither resets the breaker nor counts as a failure. `perform` does not run for a paused feature. A poller that starts while a retry is still scheduled waits for that time first, and opening a view never restarts a poller that is retrying or stopped. Slack hides its stored messages while it is stopped.

## B100: Focus reply pronouns limited to him and her

Supersedes the pronoun part of B93 (Focus reply text).

- Only him and her remain; They / them is removed. A stored value of `they`, `them` or anything unknown falls back to him, and the older `he` and `she` values keep their meaning, so decode never fails.
- The custom reply text keeps its placeholders. Text that is empty after trimming sends the default sentence.

## B101: Task group children return their result outside `do`/`catch`

Beth 0.1.0-beta.6 aborted (`__cxa_pure_virtual`) or crashed (`TaskGroup::offer`, address 0x20) when Focus auto-reply polled Slack. The cause is a Swift optimizer miscompile, present in Swift 6.3.3 and 6.4.4 with `-O` and absent with `-Onone`. A task group child of the form `do { return (index, channel, .success(try await ...)) } catch { return (index, channel, .failure(error)) }` writes only the `Result` part of the tuple on the success path, so `index` and `channel` stay uninitialized. When the garbage reads as nil, the group's iteration and the runtime's final wait both stop early, the group is destroyed while children still run, and the next child to finish calls `offer` on freed memory. Before the crash, Focus also skipped most channels.

- `FocusStore.fetchMessages` builds the `Result` in the `do`/`catch` and returns its `FocusFetchResult` once, after it (B96 had already replaced the tuple with that struct). It was the only task group child written that way.
- `FocusStaggeredHistoryTests` answers 12 channels whose histories arrive at different times. It fails only in a release build (`swift test -c release -Xswiftc -enable-testing`); `make test` builds for debug and does not catch the miscompile.
- A minimal reproduction crashes on the macOS 27 runtime too. It has not been reported upstream yet.
- A task group child that returns a tuple or struct keeps a single `return` outside any `do`/`catch`.

## B102: Lint check for task group returns and a release-only race in the MCP token provider

The B101 miscompile only shows with `-O`. `make test-release` already runs the suite in release (B96); this adds the static check and the fixes the release run found.

- `scripts/checkTaskGroupReturns.swift` (in `make lint`, for `Sources` and `Tests`, with a self-test) fails when a `return` sits inside a `do` or `catch` block within a closure passed to `addTask` or its variants, including closures nested in it. It is a text scanner, not a parser: it skips strings and comments and tracks braces. It is stricter than the bug on purpose, because the rule "assign in the `do`/`catch`, return once after it" is cheap and easy to check.
- Release-build experiments with Swift 6.4.4 (`-O -wmo`, 10 children with staggered delays) mapped the shape. It crashes when the child returns a tuple literal holding a `try await` expression inside `do`, also when nothing throws, with untyped `do`, and when the `do` sits in a closure passed to `withTaskCancellationHandler` or any generic function inside the child. It does not crash when the value is bound with `let` first, when the child calls a function that has the `do`/`catch`, when the child returns a struct, a `Result` or an optional instead of a tuple, with `return` only in `catch`, with a tuple child that has `try await` and no `do`, with `async let`, or outside a task group.
- Audit of `Sources`: `FocusStore.fetchMessages` (fixed in B101) was the only child of the crashing shape. `SlackClient.states(for:)` returned an optional struct from `do`/`catch` in a child, which the experiments show is safe; its body moved to `state(of:)` so the lint rule holds. `GitRepositoryReader`, `TasksStore`, `SlackClient+ExternalDirect`, `SlackClient+ReadState`, `ProjectScanner`, the `async let` pairs in Git and Slack, and the continuation wrappers (`ProcessCommandRunner`, `McpAuthBodyReader`, `McpWebAuthPresenter`) do not match. They pass the full release test suite.
- `SlackStaggeredSnapshotTests` answers 12 conversations at different times, so the Slack task groups are covered in release builds.
- `McpOAuthSessionTests.aFinishedRefreshDoesNotDropARunningRefreshEntry` failed now and then in release with `CancellationError`: `endSession` cancels running refreshes in a separate task, and that task could run after a new refresh had started and cancel it. A refresh entry now records the session generation it started in, and the deferred cancel only stops refreshes from before the session ended. The test failed after about 8 of 40 repetitions before the fix and passed 40 of 40 after.

## B103: Notification readers keep separate budgets

A capped list where one kind of item crowds out another.

- GitHub notifications: Beth read one page of 50 unread notifications of every kind. Watched repositories and CI easily fill 50, so a mention on an assigned task was not shown. Beth now reads `participating=true` (50) and the general list (50) and joins them by id, participating first. The closed-state query, limited to 50 subjects per request, now runs once per 50 subjects instead of checking only the first 50.
- Linear notifications: one query for the 100 newest notifications, read or not and of any type; unread ones were filtered on the Mac. A hundred read notifications hid an older unread comment. Beth now follows `pageInfo` for up to 3 pages of 100. If a later page fails, the pages already read are used.
- A GitHub pull request answer with `reviews: null` still gives the partial list. Organisations with SSO protection answer that way for the repositories the token cannot read, so the rest of the list stays visible.
- Not changed: Slack `users.conversations` for direct messages still reads at most 3 pages of 200 and does not sort by activity, so a person with more than 600 direct message channels can miss one; there is no public API that lists them by activity. `SlackClient+ExternalDirect` treats a missing `team_id` as not external (B91 accepts that when the lookup fails). GitHub `/issues` mixes pull requests into the 10 × 50 issue pages; that limit is already shown as "Showing the first N tasks". MCP tool lists (500), plugins (500) and session readers have caps that do not hide one kind behind another.

## B104: Slack unread checks keep separate budgets for direct and group messages

With a Slack account that has hundreds of group messages, Beth showed no unread messages at all. Four causes, seen with a real account (read-only, counts only):

- `users.conversations` with `types=im,mpim` lists group messages first. With over 600 group messages, the 3 pages Beth reads held no direct message at all. Direct and group messages are now listed with separate calls, each up to 3 pages.
- `conversations.info` ran for the 30 most recently updated conversations of direct and group messages together. Recent group messages filled all 30 places, so a direct message that was 25th among direct messages was never checked. Now the 30 most recent direct messages and the 10 most recent group messages are checked separately (`SlackUnreadSelector.candidates`).
- `conversations.info` returns no `unread_count_display` for group messages, and a missing count read as 0. When the count is missing, Beth now reads `conversations.history` since `last_read` (up to 20 messages) and counts plain messages from other people. This adds at most 10 history calls per check.
- A conversation that was never read has `last_read` `0000000000.000000`, which `conversations.history` rejects as `oldest` (`invalid_ts_oldest`). Beth sends `0` instead. A group message that was never read and has no unread count stays hidden, so old group chats one was only added to do not flood the list.
- Still out of scope: a direct message outside the 30 most recent (for example an old one marked unread by hand) is not checked. `users.counts`, which would avoid this, is not a public API.
- Supervision (B99): the unread count probe for a group message hides only the errors that concern that one chat (a missing `mpim:history` scope, an unknown channel, an HTTP error). A rate limit, a rejected token or a transport failure leave the probe and fail the snapshot like the `conversations.info` call does, so `SlackStore` and `FeatureSupervisor` see them and the retry ladder, the server delay and the fault banner still apply. A swallowed rate limit would have let the next poll run at the normal interval.

## B105: Every polling loop is supervised; start failures of the helper, the connector and MCP servers are reported

Phase 4 of the resilience work. It finishes B99: no hand-written `while !Task.isCancelled` loop is left in `Sources`.

- Loops moved to `SupervisedPoller`: tasks, TMetric, updates, calendar reminder tick, MCP widgets, Focus, Insights schedule, and the two session loops (processes and herdr, both under `sessions`). Each store takes a `FeatureSupervisor` in its dependencies (an untracked one when none is given, so tests and previews work unchanged) and registers its feature, so Diagnostics lists it.
- `PollerConfiguration.interval` is now a closure (a `Duration` overload remains) so Focus can switch between its active and idle interval and herdr can keep its 3 s / 30 s `PollInterval` back-off. `initialDelay` keeps the 15 s wait of the first update check and the 30 s wait of the first calendar tick. `startNow()` starts with an immediate run when the feature is healthy and otherwise honours the scheduled retry, as `SlackStore` did by hand.
- `FeatureSupervisor.addResumeHandler` replaces `setResumeHandler` and keeps every handler of a feature, because `sessions` has two pollers. `clear(_:)` is public: a new start attempt by the user (changing the connector port, reconnecting an MCP server) discards the old fault, which `reportSuccess` deliberately does not.
- Only checks whose failure is persistent and has something to fix throw, and so feed the breaker. `TaskClientError` (a token that is missing, rejected or forbidden, or a bad base URL, is permanent; a rate limit has no delay; the rest is transient) throws when every configured source failed in one refresh, so one broken source never stops the others. `McpTestError` and `TMetricError` are classified for TMetric (a server that cannot launch, needs a login, answers too much or in an unknown format is permanent; HTTP 401 and 403 are permanent, 429 is a rate limit; the rest is transient). Update checks, the calendar tick, MCP widgets, Focus and both session loops handle failures themselves and never throw: an hourly check that stopped after 43 minutes offline, or herdr not running, must not stop the loop. Focus has its own rate limit and channel back-off, and herdr keeps its `PollInterval`.
- `startup.allows` for a feature is read through `FeatureSupervisor.isAllowed`, so Safe Mode, quarantine and Resume now also reach the pollers of every feature, not only Slack.
- Start failures: `FeatureSupervisor.attempt` is the synchronous twin of `perform`. It skips a paused feature, reports an error or success, and returns the value. The helper socket (`HelperServerHost`), the connector (`ConnectorHost`) and `McpServersStore` use it or `report`. `HelperSocketError` and the new `ConnectorStartError` are `ClassifiedError` and permanent: a port in use, a blocked socket or a missing Keychain token will not fix itself, and nothing retries them in a loop, so a fault shows at once with Retry instead of a retry state nobody acts on. Retry is `resume`, which calls the handler that starts the server again. Turning the connector off or changing its port starts a fresh attempt and clears the old fault.
- An MCP server that fails to connect reports `McpServerFailure` (its name and the underlying `McpTestError`) for `mcpServers`. A launch failure faults at once; five other failures in a row fault too, and a connected server resets the count. While `mcpServers` is faulted, widgets no longer reconnect failed servers on every tick (a server that cannot start was respawned every 30 s). Connecting by hand (`reconnect`, `confirmAndConnect`, the login flow) always works and clears the fault. Retry reconnects every failed server.
- `ServiceFaultBanners` (main window) and `MenuBarServiceFaults` (menu bar panel) show `FeatureFaultBanner` and `MenuBarFaultRow` for `helper`, `connector` and `mcpServers`, with Open settings going to General, Remote connector or Accounts. The connector still keeps its own status line in its settings.
- `scripts/checkSupervisedPolling.sh` (in `make lint`, with a self-test, run by the CI lint step) fails on a `while` loop that tests `Task.isCancelled` anywhere in `Sources`. Two files are allowed one such loop each. `SupervisedPoller.swift` is the loop itself. `InsightT3SessionReader.swift` steps the rows of one SQLite query in a synchronous function with a byte budget; it is not repeated timed work and cannot be a poller. A second loop in either file fails. The allowlist is in the script; a change needs a new entry here.

## B106: T3 session reading runs out of process; MetricKit diagnostics are stored locally

Phase 5 of the resilience work. A SQLite read of another app's live database can stall on I/O or crash inside the library. Neither may take the Beth process with it.

- `InsightT3Reading` is the boundary. `InsightT3OutOfProcessReader` (used by `InsightScanner`) runs the bundled `beth` helper (`Contents/Helpers/beth`, or `BethCLI` next to the executable in development builds) as `beth insights-t3-read --database P --since S --byte-budget N --busy-timeout MS` through `CommandRunner` with an argument array. `InsightT3InProcessReader` stays the default of `InsightSessionsSource` so existing tests run without a helper; production never uses it.
- The subcommand is not in `beth help`. It runs the unchanged `InsightT3SessionReader` and prints one JSON line (`InsightT3WireResult`, version 1) on stdout. Exit 0 means the JSON describes the outcome (`read`, `busy` or `unreadable`); exit 1 means bad arguments, with one line on stderr and nothing on stdout. Arguments are checked strictly: an absolute path, known flags once each, numbers in range.
- The parent treats the output as data. A non-zero exit (a crash gives the signal number), unreadable or oversize output (over 16 MB), another version, an outcome the helper may not report (`timedOut`, `failed`, `cancelled` are decided by the parent only), too many rows (over 5000), an empty id or prompt, or an id over 256 characters is `failed`. Prompts are cut to 600 characters and stripped of control characters again. stderr is never shown: it can hold paths.
- Timeout is 20 s (`ProcessCommandRunner`); the helper is sent SIGTERM then SIGKILL. A cancelled scan stops the helper through the same runner and gives `cancelled`, which adds no note. A helper stuck in uninterruptible I/O is killed but may stay as a zombie until the I/O returns; the app is not affected. Insights shows "T3 Code (reader took too long)" or "(reader failed)". There is no in-process fallback: it would run the code we moved out to protect the app. A missing helper (for example `swift run Beth` without `BethCLI` built) is `failed`.
- The `while !Task.isCancelled` row loop in `InsightT3SessionReader.swift` stays and stays allowed in `checkSupervisedPolling.sh` (B105); it now runs only in the helper.
- Crash reports of the helper are named after its executable (`beth-*.ips`), which Beth's crash reader does not list (it reads `Beth-*.ips`). A helper crash therefore shows only as the "reader failed" note.
- MetricKit: `MetricKitReceiver` subscribes to `MXMetricManager` in `applicationDidFinishLaunching` and unsubscribes in `applicationWillTerminate`, in every mode (Safe Mode too), because diagnostics matter most when something is wrong. `start` and `stop` are idempotent and thread-safe. The manager is a protocol (`MetricKitManaging`) so tests use a fake; `MXDiagnosticPayload` cannot be built in tests, so the receiver only turns each payload into `jsonRepresentation()` data and hands it to `MetricKitDiagnosticRecorder` (an actor), so parsing and file writes never run on the main thread. Metric payloads (`MXMetricPayload`) are ignored.
- The receiver passes `timeStampBegin` and `timeStampEnd` of each `MXDiagnosticPayload` (real `Date` values) with the JSON, and the parser uses them first, so a payload that MetricKit delivers again gets the same id. Apple writes the text form without a zone (`2025-12-17 20:33:20`, local time); the text is only a fallback, read in the current time zone (a zone in the text is respected), and the receive time is the last fallback. All code reaches the store through one shared `MetricKitDiagnosticRecorder` actor, so Clear cannot race with an append, and the store checks the file size before reading it.
- `MetricKitPayloadParser` reads only named fields (kind, time range, app and OS version, exception type, signal, termination reason, hang or launch duration, CPU, sampled time and writes) and the attributed thread's heaviest call path as `binary +offset` (at most 12 frames, depth 64). Device model, bundle id, binary UUIDs and addresses are not copied. Text goes through `CrashSanitizer` and is cut to 160 characters; measurements must be plain short text. At most 20 entries per kind and 8 MB per payload. MetricKit has no symbols, so `CrashAttribution` cannot name a feature for these entries.
- `MetricKitDiagnosticStore` keeps the newest 50 in `metrickit-diagnostics.json` (0600, atomic write, at most 1 MB, a damaged or newer-version file reads as empty). The id is a hash of kind, time, exception, signal, duration and frames, so a payload that MetricKit delivers twice is stored once. Settings → Diagnostics → System diagnostics lists the newest 10 and can clear the file. Nothing is uploaded.

## B107: Vacation Mode reuses the Focus Slack engine and takes precedence over Focus

Vacation Mode answers one-to-one Slack messages and mentions with an away note, as the user.

- `VacationStore` is a separate store with its own supervised poller (`FeatureId.vacation`, 60 s while on). It is not part of `FocusStore`, because Focus owns the waiting list, the reminders and the TMetric link, and a vacation reply must create none of them. It reuses the Focus pieces that decide whether a message may be answered: `FocusDirectMessageFilter` (eligible chats, person messages only, nothing since the user last wrote), `FocusChannelPlanner` and `FocusChannelScan` (which chats to read, and since when), `FocusDirectFetcher` (parallel history reads; moved out of `FocusStore+AutoReply.swift` unchanged), and the `SlackDirectMessaging.post` call. No second posting path exists. `SlackOutgoingMessage` gained an optional `threadTs`, sent as `thread_ts`.
- Mentions come from `search.messages` for `<@user id>` (`SlackVacationMessaging.mentionMessages`, the same query the Slack inbox uses; it needs `search:read`). A mention qualifies only if a person wrote it (no bot, app, subtype, Slackbot, or the user), the text contains the user's `<@id`, it is not in a one-to-one chat, the channel is not Slack Connect, and it is newer than the moment Vacation Mode was turned on. The reply goes into the thread (`thread_ts` is the thread root, from the match or the permalink, else the message itself) so a public channel gets no top-level post.
- Dedupe keys are `dm:<channel>` for a chat and `thread:<channel>:<root ts>` for a mention, saved with the time in `vacation.json` (0600, atomic, version 1, at most 500 keys, no message text). The file is loaded only while the toggle is on, and is cleared whenever Vacation Mode turns off, by hand or by the return date, so an off/on cycle starts clean. A mention only the same sender repeats in a new top-level post gets a new reply; the key is the thread, as asked.
- Each Vacation Mode run has a `sessionId`. Turning it on or off starts a new one. A reply that finishes after that (or any failure of it) is dropped, so it cannot write into a cleared `vacation.json`. "Check again" (`retry`, also used when the token changes) clears only the problem, the send block, the cached account and the mentions note. Failure backoff, the rate limit and open attempts stay until Vacation Mode turns off or on.
- `search:read` is read from the token scopes at the start. If it is missing, or Slack answers `missing_scope` for the search, mentions are skipped and `mentionsNote` says so; direct messages and the reply count stay visible.
- Sends that fail in an unclear way (transport, HTTP, decoding) keep the attempt and back off 300 s. For a chat the next scan adopts an own message with the same text as the reply, as Focus does. A mention thread has no cheap check, so a rare duplicate thread reply is accepted over a lost one.
- The return date is saved as a calendar day (`VacationReturnDay`, `yyyy-MM-dd` in `vacationReturnDate`), not as a `Date`, so it does not move when the Mac changes time zone. Midnight is rebuilt from `TimeZone.autoupdatingCurrent` each time it is checked or formatted (the default of `VacationStoreDependencies` and `FocusStoreDependencies`, injectable in tests). The day ends Vacation Mode at the start of that day. It is the day the user is back, so no away note is sent on it. The check runs at start, on every poll and before every send. `setEnabled(true)` refuses while the return date is today or earlier, and the picker starts at tomorrow.
- Precedence: while `settings.vacation` is active and `FeatureSupervisor.isAllowed(.vacation)`, `FocusStore` sends nothing and moves its start time to now on each poll, so messages from the vacation are never answered by Focus later. If Vacation Mode is paused (Safe Mode, quarantine, fault), Focus answers as usual, so a message gets one reply or none, never two. `.vacation` is not allowed in Safe Mode or minimal mode, so no background reply is sent then.
- Known limit: a vacation reply is an own message, so `FocusReplyCheck` treats it as the user's answer and drops a waiting person that Focus still lists from before the vacation.

## B108: Fail closed on repo config, saved files and auto-replies

- The git config probe also lists `gpg.ssh.defaultKeyCommand`, `core.alternateRefsCommand`, `interactive.diffFilter`, `pager.*`, `hook.*` (config-based hooks ignore `core.hooksPath`), `difftool`/`mergetool` commands, trailer commands and `gc.recentObjectsHook`.
- `local-tasks.json` and the Inbox triage file are never overwritten when they cannot be read, cannot be decoded or have a newer version. The storage checks again on every save, the store saves nothing for the rest of the run, and the Inbox shows the path. We refuse instead of moving the file aside, so a newer Beth finds its file where it left it.
- A Focus reply is checked again right before the post: Focus still on, Vacation Mode not in charge, same Focus run.
- A failed `users.info` lookup, or an unknown own or user team id, counts as external and is not cached.
- A mention reply whose response was lost is adopted when the next thread read finds Beth's own note, so the thread is closed.
- Vacation Mode reads a mention thread (`conversations.replies`) before it replies. Any failure sends nothing, except `missing_scope`: the history scopes are optional, so the reply goes out as before. After an unclear send failure a mention is tried at most 3 times with the thread check, and not at all without it. This replaces the accepted duplicate in B107.

## B109: Recovery from cancelled polls, outages and startup crashes

- A restarted poll is not a failure. Slack and Tasks put the previous state back when their task is cancelled. `SupervisedPoller` starts a new loop only after the cancelled one has ended, so the new one is not skipped as overlapping.
- `CircuitBreaker` waits 30 seconds, 2 minutes, then 5 minutes. A breaker opened by transient failures is half-open every 5 minutes: the poller makes one attempt, and success closes it. A permanent failure still waits for Resume. A probe counts as stopped for what is shown: the notice stays and Slack keeps its old messages hidden until a probe succeeds. A rate-limited probe waits for the server delay, at least 5 minutes. This replaces the ladder in B95 and B99. Parts without a poller (helper, remote connector, MCP servers) still wait for Retry.
- The launch breadcrumb is cleared after each startup step. A crash later in the 45 second window still counts as a failed start, but no longer quarantines the last step (MCP servers).
- A timer switch that stops the old timer and then cannot start the new one reports no running timer.
- CI runs on `macos-26-intel` because hosted `macos-26` arm64 runners were not acquired for jobs. `macos-15` cannot run test binaries that need macOS 26. The release workflow runs `make test-release` before it builds.

## B110: A closed voice action registry and a whole-phrase grammar

Voice control mode, step 1 of 5. Supersedes the part of B52 that rejected a separate voice grammar and ran fuzzy palette matches, and the B83 "advisor path" that opened ⌘K with unknown words.

- `VoiceAction` is a closed enum. Each case has one `VoiceActionRisk`: immediate, undoable, confirm or screenOnly. ⌘K items get their tier from the allow-list `PaletteVoicePolicy`. An item without a tier never runs. This replaces the deny-list, which let every new item (and "focus" for Toggle Focus) run from voice.
- The drift B52 feared is covered by `VoiceRiskCoverageTests`: it reads the palette source files and fails when an item id has no tier, or when `VoiceSection` or `VoiceSettingsTab` differ from the app's enums.
- `VoiceGrammar` matches whole phrases only: control words, then grammar phrases, then exact palette titles. No match does nothing and never opens the palette. Ask Claude is typed, not spoken.
- Focus and Vacation Mode need a confirmation in both directions. `VoiceConfirmation` expires after 15 s, needs a later utterance, and ignores Return for 600 ms after the card appears or gets the keyboard again. The capsule takes the keyboard once per card. Closing a terminal tab is bound to the tab named on the card. Agent replies accept "confirm" or a click, never Return (B83). The executor checks live state again before it acts.
- Screen-only actions only open a screen.
- Still push-to-talk. No always-on microphone and no model fallback.


## B111: Voice triage, filters, task add, timer phrases and undo

Voice control mode, step 2 of 5.

- Inbox keys, the row menu and voice all run `InboxCommandRunner`. J, K, E and H behave as before.
- The Inbox, Tasks, MCP and Plugins search texts live in `AppModel.filters`. Leaving a section clears its text, as the view state did before, so "Show in section" never lands on a hidden row.
- "filter", "add task" and "start timer" take free text. The command words must open the sentence, and the rest keeps its spelling.
- Triage phrases need the Inbox on screen. Voice refuses to dismiss a waiting Focus reply, because that cannot be undone.
- "start timer <note>" and "stop timer" are confirm tier. Beth reads the timer before it shows the card and again after confirm, and refuses if it changed.
- Undo stays one step. It restores done and snooze (also a new assignment or a completed Beth task) and removes an added task.
- A task added by voice has the origin "Voice". Older versions show it as "Remote connector".

## B112: Voice listening engine

Voice control mode, step 3 of 5. No mode in the app yet.

- `UtteranceEndpointer` ends a turn after 700 ms with unchanged text, or at 15 s. Only final text is returned. Pending partial text first asks for `finalize`; with no final result after 1 s, or with speech or partial text still running at 15 s, the whole turn is dropped, so a cut-off sentence never runs.
- A turn ends only after 700 ms with both unchanged text and audio below level 0.25, because partials arrive in batches of about 4 s. Audio heard after the last text change is finalized before the turn is used.
- A partial word carries the whole range since the last finalization, so partials are kept when they end after the last turn boundary (turn delivered, dropped or decided). A final is used only when its first word, punctuation not counted, began after it, so old speech cannot confirm a new card. A sound with no text yet is finalized after the same silence, so two commands do not merge.
- If audio was loud in the 700 ms before a boundary, every result is ignored until 700 ms of quiet, then the boundary is set. The tail of a sentence cannot confirm a card.
- A segment that got no audio never ends its results, so it is not rotated and is dropped without waiting. Any other segment gets 2 s to drain, and a timeout is reported as a failure, so a half-heard sentence never runs.
- "Finalize" closes the `SpeechAnalyzer` and starts a new one on the running microphone. `finalize(through: nil)` on a kept analyzer turned the next phrase into "..." in tests, and `finalize(through:)` with a time had no usable effect. `finalize` runs outside the start/stop queue, so it never keeps the microphone open.
- `VoiceControlSession` stops capture while suspended, so push-to-talk gets the microphone and Beth does not hear itself. An open confirmation or decision is restored on resume. It accepts English and German only, through `SpeechAnalyzer`.
- A stream that ends, an `ended` event, or 3 s without an audio level is a failure, in both sessions. Push-to-talk then shows the error and drops the words, because a cut-off sentence must not run as a command. The heartbeat uses `SuspendingClock`, so Mac sleep does not count.
- A device change builds a new `AVAudioEngine`, with 3 attempts 300 ms apart. Only when all fail is a fault reported.

## B113: Voice Control Mode

Voice control mode, step 4 of 5.

- `VoiceControlMode` in `BethCore` owns the lifecycle. The app only wires buttons, the HUD, system notifications and the command runner. The mode is never stored, so it is off at every launch.
- It needs "Turn on voice input", which stays the one switch that lets Beth use the microphone.
- `FeatureId.voiceControl` is separate from `.voice` and is paused in Safe Mode. Its startup step only wires things, so "Resume all" never opens the microphone. Microphone faults are reported to `.voiceControl`; a refused permission or an unsupported language is not a fault.
- Off on screen lock, sleep, display sleep, user switch, or `VoiceControlPreferences.idleLimit` (5 minutes) without a matched command.
- `VoiceControlRoute` gates each utterance: behind other apps only "show Beth" and "stop listening"; with a sheet, dialog or ⌘K open only "cancel" and "stop listening". "confirm" also passes for a pending agent reply, because that confirmation is itself a sheet. "scroll" comes with step 5.
- Voice Control notices and confirm cards never take the keyboard, so ambient speech cannot capture typing. Push-to-talk keeps its focus behaviour.
- Stopping the mode, or a lock or sleep, drops the pending confirmation. A voice language change stops the mode.
- `SpeechGate` closes the microphone while `SpokenAlertSpeaker` speaks, plus 300 ms.
- Push-to-talk suspends the mode and waits for its capture to stop before it starts. The mode resumes when the push-to-talk phase is idle again.
- The endpointer's flush and speech level (0.25) stay as they are until step 5 measures them on real hardware.

## B114: Voice Control reach and polish

Voice control mode, step 5 of 5.

- Scroll, row selection, "type …" and "what can I say" are immediate actions. Behind other apps they are ignored. With a sheet or ⌘K open, scrolling is the only one that passes.
- Scroll and type run from `VoiceControlCoordinator`, not through the main window, so they never open or focus a window.
- Scrolling moves one `NSScrollView` of the front window or its sheet: the one holding the focus, else the largest, else with ⌘K open the last one in the view tree. It moves 80 % of the visible height.
- Numbered rows exist for Inbox and Tasks only, the lists with voice selection. Numbers count the whole filtered list, not only the rows on screen.
- "type …" inserts only into an editable `NSTextView` that is not inside a terminal view and not a password field. The terminal check comes first, so ambient speech cannot reach a shell. Push-to-talk dictation into the terminal is unchanged: it is a held key.
- Spoken feedback is off by default, speaks only while Voice Control is on, and goes through `SpokenAlertSpeaker`, so `SpeechGate` closes the microphone. It speaks English, as the messages are English.
- Unmatched speech and unknown agent names are shown, never spoken, so Beth does not answer every stray sentence.
- Push-to-talk, stopping the mode and answering a confirmation stop the feedback voice.
- `SpeechGate` numbers each utterance. A cancel followed by a finish cannot reopen it early, and a reused memory address cannot either.

## B115: Ambiguous herdr panes are refused, and Inbox undo is one shared step

- herdr reports only a folder for an agent. With more than one claude agent in a folder, or more than one open session or Claude process there, nothing ties a pane to a session, so `SessionStatusMerger` sets no pane id and no herdr status and marks the sessions `isPaneAmbiguous`. Jump and reply are refused. Pairing by list order could type a confirmed reply into another agent. The cost: two agents in one folder lose herdr status and jump until only one is left.
- A process is counted even before it has a transcript. Any `claude` process in the folder counts, including a headless one, which errs toward refusing.
- The Inbox detail does not mark task notifications seen on appear, because undo selects the restored row and a notification-only assignment would vanish at once. A seen `assigned:<ids>` revision still covers `assigned`, so reading the ids elsewhere is not new activity.
- "Open" uses the same evidence as the live list. Without a process scan, any hook state that was never closed counts, which errs toward refusing.
- `LastActionUndo` is the one undo slot. `InboxCommandRunner` records keys, menu and voice triage there, so ⌘Z, the Inbox undo bar and voice "undo" cannot undo the same step twice. ⌘Z only takes back triage; in a text field it stays the normal text undo.
- Done on a new assignment records both the known issue and a done revision. An unread assignment notification gives the entry its revision even for a newly seen issue, so Done keeps it hidden.

## B116: One Focus reply per chat per session, approved widget schedules, spoken widget refresh confirms

- Focus records a conversation as handled once it auto-replies there, sees a waiting entry answered, or sees an own message newer than the Focus start. A handled conversation is not read or answered again until Focus is turned off and on. The ids are saved as `handledChannelIds` in `focus-pending.json`, so a restart keeps them. A session-long rule was chosen over a cooldown: the person already knows you are focused.
- A pinned widget runs on a schedule only with an approval that matches its server id, tool name and the SHA-256 of its arguments encoded with sorted keys. A server's `readOnlyHint` alone is not enough, because the server can change what the tool does or claims. Pinning grants the approval; a changed server, tool or arguments no longer matches. Widgets saved before this have none and show "Approve…" on their card; the Inbox lists every unapproved widget, menu bar ones too. Refresh by the user still needs the tool to classify as read-only, but no approval. The approval does not cover the server's own settings, such as its URL.
- A spoken widget refresh (`mcp-widget:`) asks for confirmation, since it calls an external tool.
- A reply or dismiss counts for the current session only if it belongs to it: your own message is newer than the Focus start, or the entry's send began after it.
- `ps` loses quoting, so `-p` and `--print` count only as the first argument or after known single-value flags; anything else counts as interactive. `mcp serve` is also left out of open session matching.
- Headless `claude` processes (`-p`, `--print`, `mcp serve`) no longer count toward the per-folder process count of B115. This replaces its "including a headless one".

## B117: Auto-replies fail closed, one running copy, confirm before turning on

- `focus-pending.json` and `vacation.json` are read through `StoredFile`. A missing file is an empty state. A damaged, unreadable or newer file, or a failed save, stops that feature's replies until Beth is opened again, and the file is left as it is.
- The state is saved before each send, so an unwritable file stops the send instead of losing the record of it.
- The app takes an exclusive `flock` on `instance.lock` in its support folder. A second copy activates the first and exits. The update relaunch releases the lock before it opens the new copy. If the lock file cannot be opened at all, Beth starts anyway.
- The menu bar asks before it turns Focus or Vacation Mode on, inline in the panel, because a dialog can close the panel.

## B118: Check git state again right before a write

- `GitActionService.run` probes the repository config before every git write, including the conflict resolver's. A risky local or worktree setting without a matching approval, or a failed probe, refuses the write. The scan's cached trust is not enough, because any local program can edit the config after it.
- The push sheet resolves remote, source, destination and `git remote get-url --push --all` once and shows `remote/branch`. The push resolves them again and refuses on any difference.
- The config probe reads `git config -z`, so every line of a multi-line value is in the fingerprint, in git's order. Approvals saved with the old format no longer match and are asked for once more.
- The push sheet and conflict window probe before reading, and every read sets `log.showSignature=false`, so `git log` cannot start a repository's `gpg.program`.
- The reset sheet records `HEAD`, branch and `git status` entries when it opens. The reset refuses if any of them differ. Changes inside a file that is already listed are not detected.

## B119: Token checks, reminder clicks, kept filters, slash secrets, helper stop

- Saving or removing a token refreshes only the sections that use it: GitHub, GitLab and Linear refresh Tasks; Slack refreshes Slack and resumes Focus and Vacation Mode. A faulted section is resumed. A section paused by Safe Mode stays paused, and the account row says so. A refresh or Focus or Vacation poll already in flight finishes first, then runs again, so a late rejection of the old token cannot block sends.
- A click on a meeting reminder opens the meeting in Beth's Calendar section, like other notification clicks, not in Calendar.app, which has no documented link to one event.
- Leaving a section now keeps its filter text. This replaces the clearing in B111. The cost: "Show in section" can land on a row the kept filter hides.
- A value with `/` counts as a secret only if it is at least 32 base64 characters, mixes digits and both cases, and no segment reads like a word. Paths and URLs fail one of these. The cost: a secret that starts with `/` or holds a word-like segment is missed.
- `HelperSocketServer.stop()` cancels running handlers, shuts their connections and drops late replies. Each start has its own generation, so an old accept loop ends.

## B120: Low and hardening leftovers from the Beth UI review

- Connector `Origin`: a request without the header is allowed, with or without an allowlist, because it still needs the bearer token. Browsers send `Origin` on every cross-origin request and every POST, so the allowlist stops web pages; command line and server clients send none. A present `Origin` must match exactly, and an empty one is refused. No `requireOrigin` option: the remote services Beth is made for are not browsers.
- `McpServersStore.run` takes only an `McpRunAuthorization`. `confirmedByUser` is the one way to run a tool that is not read-only. `readOnlyRun` and `approvedSchedule` are refused by the store when the tool does not classify as read-only, and `approvedSchedule` cannot be built for a widget without a matching approval.
- Voice tiers agree: a spoken widget refresh asks first, spoken `start timer <note>` and `stop timer` ask first, and the palette titles "Start timer" and "Stop timer" stay immediate because they only open a sheet with its own buttons.
- Connector approval requests ignore quiet hours and mute, because a tool call waits for the answer. A macOS Focus can still hide the banner.
- A push-to-talk command no longer brings Beth to the front unless it shows something (`VoiceWindowPolicy`). Commands run from an app-level context, so no window has to exist.
- On wake, TMetric, Tasks and Slack restart their poll, only when it was started. The poll loop keeps a stopped or paused part stopped and keeps a pending retry time. A faulted part keeps its recovery probe timer. Calendar keeps its own wake refresh. Other pollers keep their timers, as stale state there does no harm.
- Token presence is read off the main thread when Beth becomes active. `VaultSecretStore` itself and the reads in account lists, sign-in state and startup stay synchronous: their callers need the answer in place, and changing them is a broad rewrite.
- The window minimum shrinks to the screen, and the menu bar panel scrolls its sections while the buttons stay in place.

## B121: Conflict, secret, git, uninstall and process hardening from the second audit

- Apply and the whole-file choices re-read the conflict first. If its stages differ from the ones on screen, nothing is written and the window loads again.
- A merge session and its "do not ask again" choice belong to the path plus the mode and object id of every conflict stage. Finishing an operation also drops them and any AI state.
- Conflict stages are read as bytes. A stage that is not valid UTF-8 is a binary file: whole-file choices only. A failed `git show` of a present stage is a load error, not an empty side.
- A conflict with a symbolic link offers whole-file choices only, and Beth never writes through a link. A submodule conflict stages the chosen commit with `update-index --cacheinfo` and leaves the submodule folder as it is.
- `-H` and `--header` arguments are checked by header name and value, and every argument is scanned for tokens.
- The config probe also lists `core.worktree` and `submodule.recurse`, and every write sets `submodule.recurse=false`, so a reset, pull or continue cannot run submodule filters from configs that were not probed. A repository that sets either key, including a submodule checkout that has `core.worktree`, needs approval.
- Hook files are not probed or fingerprinted. Writes run the hooks in the repository's hooks folder on purpose, as a terminal does (see the write actions entry above), and approval covers config only. Planting a hook needs local write access to the repository.
- Uninstall stops when hook removal fails or a settings file cannot be read, so the hook script and the app stay while settings may point at them. Unchecking the hooks item skips this.
- A timeout, cancel or MCP server close signals the child's whole process group. `Process` already starts each child as the leader of its own group.
- The reset snapshot also hashes the unstaged and staged diffs (`--full-index`, so binary files add only their blob ids), plus the mode, size and modification time of each untracked file.

## B122: Hardening from the third security audit

- Every background and read git request sets `GIT_NO_LAZY_FETCH=1` and `GIT_ALLOW_PROTOCOL=none`, so a partial clone cannot start a transport during a scan. Only the clicked actions (`userRequest`) may use the network. An unapproved repository is read with ref names only, without commit dates, so no commit object is opened.
- The config probe also lists every `http.*` key, `remote.*.proxy`, `lfs.customtransfer.*` and `lfs.extension.*`. A list of single `http` keys missed some, so the whole section needs approval.
- `RepositoryRiskInspector` is the one source of the approval fingerprint for the scan, writes and Insights. It adds executable, non-sample hooks (name and SHA-256) and every populated nested repository listed as a gitlink, with its own config and hooks. A nested repository's `core.worktree` is ignored only when `git rev-parse --show-toplevel` and `realpath` give the same folder, because every ordinary submodule has it. Foundation path handling collapses `..` before it follows links, so it is not used for this. A repository with config findings only keeps its old fingerprint, so earlier approvals still hold.
- This replaces the B121 rule that hooks are not probed: an extracted archive can carry `.git/hooks`, so planting one needs no local write access. A hooks folder outside the repository that the user set globally is the user's own and is not probed.
- `git diff` for the reset impact passes `--ignore-submodules=all`. `-c diff.ignoreSubmodules=all` is not used, because `submodule.<name>.ignore=none` overrides it.
- The approval sheet lists the findings and passes their fingerprint to `approve`, which probes again and refuses a different one.
- The MCP command confirmation shows plain environment values, hides Keychain values until "Show hidden values" is ticked, and warns about loader variables and inline-code flags. The confirmation hash still covers Keychain references, not their values.
- `SecretDetector` also checks URL user names, `-u`, `--user`, `--proxy-user` and `--oauth2-bearer`, and `NAME=value` or `NAME: value` with a secret-like name. It reads the line by hand with bounded scans instead of a regular expression, so a long line stays linear.
- A staged update keeps a SHA-256 over every file, mode and link of the bundle. The installer moves it next to the app, then checks the hash, the code signature (Security framework, because the install on quit is synchronous), the bundle identifier and the version before the swap.
- The inspector fails closed: an unreadable hooks folder or hook, or nesting deeper than 8 levels, is an error, so writes are refused and nothing can be approved without being read. Only a missing hooks folder counts as empty.
- `switch`, `stash apply` and `stash pop` pass `--quiet`, because their closing status report runs a nested repository's filter. Before them, the gitlinks of the target trees that are not in the index yet are probed too, and any finding refuses the action.
- "Continue" runs whatever the files in `.git` say, and an archive can carry them. `OperationState` allows only known regular files in `rebase-merge`, `rebase-apply` and `sequencer`, only `pick`, `drop` and `noop` steps (`revert` in `sequencer/todo`), no strategy, no `mainline` (a revert of a merge brings in any parent, so it is finished in a terminal), and no `git apply` options. `MERGE_AUTOSTASH` is a ref, so it is resolved with `rev-parse`, not looked up as a file. It probes the gitlinks of the commits still to apply and of every autostash, also before "Abort". An interactive rebase with other steps is finished in a terminal.
- Pulls pass `--no-autostash`: git applies an autostash with a status report that runs a nested repository's filter, and the flag also overrides `branch.*.mergeOptions`. `pull.twohead`, `pull.octopus` and `branch.*.mergeoptions` need approval, because they can name a merge strategy program.
- A hooks path that exists and is not a folder holds no hooks, so `core.hooksPath=/dev/null` does not lock the repository. Hook links are followed with `realpath`; a link that cannot be followed is an error.
- Predicting which trees git brings in kept missing cases, so `switch`, `stash apply`, `stash pop`, both pulls, "Continue" and "Abort" also inspect every nested repository already on disk that the index does not cover: every one `ls-files --others` reports without ignore rules. It runs with `GIT_INDEX_FILE` set to the nonexistent `/var/empty/beth-no-index`, because a tracked file, gitlink or sparse folder in the index hides what is on disk. `/var/empty` belongs to root, so nothing can plant that index. A risky or unreadable one refuses the action and cannot be approved. Only settings and hooks the approval scan of the main repository also found, at the same path with the same key and value, are left out. They are compared raw, because the shown text drops invisible characters. The same listing runs again inside every repository found, so one inside an untracked repository is seen too; nesting more than eight levels deep, or a failed listing, refuses the action. `ls-files --others` exits 0 for a folder it cannot open, so any error output counts as a failed listing. A linked worktree of the same repository is not reported for the hooks and for a local config key whose values, in order, match the main repository's own probe. Any other key, such as one changed through `includeIf.gitdir`, is reported. A nested `core.fsmonitor` set to a false value is ignored, because SwiftPM writes it into every checkout.

## B123: CI caps how many tests run at once

- Swift Testing starts every test at once. On the 4 core CI runner, tests that start processes or poll then waited tens of seconds for a turn, and deadlines of 5 to 60 seconds failed at random.
- CI sets `SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=8`. `swift test --num-workers` only applies to XCTest. One helper socket test waits 60 seconds instead of 5; the other test deadlines stay as they are.
- The variable is experimental. If a toolchain drops it, the tests still run, without the cap.
- `InstanceLock.release` unlocks before it closes. A child that is between fork and exec holds a copy of the descriptor, so closing alone could leave the lock held.

## B124: Protect conflict resolution work

- "Abort" in the operation banner opens a confirmation sheet. Cancel is its default button, and a hidden cancel button lets Esc close it.
- `GitActionService.perform` refuses an abort that does not carry `GitConfirmation.abort`. `GitActionService.run`, which takes raw git arguments, is internal to `BethCore`, so the app cannot go around that check.
- A file marked resolved is read-only in the conflict window. `mutateSession` ignores it, AI resolve is off for it, and its controls are disabled. Applying drops its AI proposals, and an AI answer that arrives later is dropped too.
- While an action runs in the conflict window, `mutateSession` ignores changes, so nothing on screen differs from what is being written.
- "Resolve…" makes an open conflict window read the conflicts again, unless it is already loading or writing. A file that was resolved and conflicts again starts with a new session and asks before applying.

## B125: MCP connection reliability

- `responseTooLarge` is transient, not permanent. It replaces the old classification: one oversized answer says nothing about the next one, so a retry is allowed.
- The 1 MiB limit applies to one message (a line, or the data of one server-sent event), not to all traffic of a connection. Unread stdio output is capped at 4 MiB, and notifications at 1 MiB, so a flooding server cannot grow memory without end.
- A server `ping` is answered on stdio and HTTP. On stdio it is answered even when no request is waiting. All writes to a server go through one serial queue per process. On both, at most 8 replies wait, so a server that floods pings cannot grow that queue or start unlimited requests. A stdio line that cannot be decoded is still passed on, so its request is matched by id.
- "Connect" clears the MCP servers fault only when the feature is faulted, so repeated attempts count toward the breaker until a success. The automatic retry after a resume does not clear it.
- Each connection attempt has its own identity. A newer attempt makes the older one stale, and the older one shuts its client down.

## B126: Projects and git view state

- Project and git action buttons sit in `WrappingRow`, a SwiftUI `Layout`, so labels wrap to a new row and are never cut off. The arithmetic lives in `RowArrangement` in `BethCore`, where it is tested. `scripts/checkParameterCount.swift` exempts `sizeThatFits` and `placeSubviews`, because the `Layout` protocol fixes their parameters.
- `ProjectsStore.refreshRepository` ignores paths outside the current projects folder, so a late file event or a window left open cannot bring back a project from the old folder.
- Start task asks `writeRefusal` for the chosen repository when the sheet opens, because the scanned trust can be stale. The runner still checks again before each write.
- The conflict window remembers which operation it loaded (`MERGE_HEAD`, `REBASE_HEAD` and the like). When that changes, it drops its files and merge sessions.

## B127: Status and error messages say what is true

- A GitHub or GitLab base URL is saved only when it is a valid https URL. A bad value saved by an older Beth gives a task client that throws `invalidBaseUrl`, so Tasks shows the URL error and not "not set up".
- `beth tasks` waits for a running refresh, then fails when any task source failed. The items Beth still holds go to stdout and the errors to stderr.
- A transcript is unreadable when it has damaged lines and no line that parses. It stays listed, so it is not lost silently, but it cannot be resumed.
- Settings → Diagnostics shows "Off" or "Not set up" instead of "Running" for features with nothing to run. Fault and pause texts are unchanged.
- A damaged `mcp-widgets.json` is never written to, so no backup copy is needed.

## B128: Slack auto-replies are at most once

- Beth saves the attempt before it posts an auto-reply: `attempted` (keys only) in `vacation.json`, `attempts` in `focus-pending.json`. Both fields are optional, so older files still load and the file version stays 1.
- An attempt that is still saved at launch has an unknown outcome. Beth never sends it again, even if Slack's history does not show it. A lost reply is better than a duplicate. Vacation Mode counts it as replied. Focus keeps the person under "Waiting for your reply".
- A refusal that proves nothing was posted removes the saved attempt, so it can be sent later, also after a restart.
- Within one run, a send with an unclear result is still retried after the backoff when Slack's history does not show it.
- Slack's `fatal_error` and `internal_error` are unclear results, because Slack may have stored the message. A refusal of a retry keeps the earlier unclear attempt.
- Focus keeps the digests of every unclear try, on the attempt and on the waiting entry, so a reply that shows up late is not read as the user's answer.
- Insights calls a skill unused only when its `SKILL.md` has not changed for 30 days, so a new skill is not flagged.
- `focus-pending.json` holds a SHA-256 digest of the reply text, not the text, so Beth can still recognise its reply in Slack's history.
- Slack's `Retry-After` is capped at one hour.
- A conversation list cut off by the page limit is shown as a Slack problem line.

## B129: Terminal drawer, running programs and help

- Terminal drawer visibility is not saved. Tabs do not survive a quit, so a saved "open" drawer came back empty.
- A tab is busy when the terminal's foreground process group is not the shell's. Closing a busy tab or quitting asks first. Voice already confirms a close, so its card names the running program instead of a second dialog.
- "Close terminal tab" is hidden only in the command palette list. Voice still finds it and answers that no tab is open.
- Help opens the manual copied into the app, so it matches the installed version. The GitHub page is the fallback.

## B130: Login answers, cancelled MCP calls and app-target tests

- The OAuth callback `iss` must equal the discovered issuer, as an exact string (RFC 9207). A missing `iss` is refused only when the server metadata says it sends one. PKCE and `state` do not stop a mix-up between two authorization servers.
- Cancelling an MCP call closes its connection, like a timeout, because a stdio read cannot be cancelled. It throws `CancellationError`, is not retried and does not count towards the restart backoff. The MCP store and widgets treat it as neither success nor failure: a cancelled connect returns to idle, a cancelled run records nothing.
- `BethTests` tests the app target, for wiring between hosts and views that `BethCore` tests cannot see.

## B131: Every release carries an update signature

- `Resources/UpdatePublicKey.txt` holds the publisher's public key, so every build can install updates. A test fails when the key is missing or is not 32 bytes.
- Every release tag, beta included, fails without `UPDATE_SIGNING_KEY`, before anything is built, and always attaches the `.sig` file. A release without it (as `0.1.0-beta.8` was) cannot be installed by Beth. This replaces the beta exception. Developer ID signing and notarization rules do not change.
- The check that the private key matches the public key runs in CI on pushes to `main` and on pull requests from this repository, so a mismatch shows before merge. Forks and Dependabot are skipped, and `pull_request_target` is never used. A pull request can change the signing script and read the key, but anyone with write access can already run a workflow on a branch, so a limit to `main` adds no real protection. The release workflow checks the signature again before it publishes.

## B132: Updates install automatically by default

The owner wants updates to be automatic for everyone. This replaces the opt-in default of B94.

- "Download and install updates automatically" is on when no choice is stored, also after an upgrade from a version where it was off and never touched. A stored choice is kept.
- With automatic checks turned off, nothing is downloaded by itself. A build without a public key installs nothing.
- The signature and code signature checks do not change.
