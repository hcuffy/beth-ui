# Plan: Beth, a personal macOS productivity companion

## Context
Beth is a native Mac app (menu bar + full window) for one person's working day. It pulls the things that need you into one place: which Claude Code agents work or wait, what is assigned to you on GitHub, GitLab or Linear, unread Slack messages, your next meeting and your running timer. It can start a task with one click, has a built-in terminal and a command line helper, and sends desktop notifications. Every service is optional; a section shows once its service is set up. It is built for a single person's own machine, not for a team or an organisation.

Decisions made: **menu bar + full window**, **native Swift/SwiftUI**, **direct APIs with tokens (Keychain)**, **nothing leaves the Mac unless you confirm it**. Why: see [`DECISIONS.md`](../DECISIONS.md).

Background:
- herdr (terminal multiplexer for agents): `herdr agent list` returns JSON with `agent_status`, `cwd`, `pane_id`, `terminal_title`; `herdr agent focus|prompt|read` exist.
- Claude Code keeps transcripts in `<config dir>/projects/*/*.jsonl`. Config dirs are `~/.claude` plus any `~/.claude-<name>` used with `CLAUDE_CONFIG_DIR`. Open sessions are found with `ps` + `lsof` (cwd), and `claude --resume <id>` reopens one.
- TMetric: Beth talks to the user's local TMetric MCP server (stdio) instead of the raw API (DECISIONS B28).
- Code hosts: GitHub (github.com or Enterprise) and GitLab (gitlab.com or self-hosted), one or both at once, base URLs in Settings. Linear: GraphQL. Slack: Web API with a user token.

## Architecture
SwiftUI app, `LSUIElement` with an optional Dock icon setting. Swift 6, macOS 26 or newer, Swift Package Manager only (no Xcode project).

- `MenuBarExtra(.window)`: compact panel with agents, Inbox line, tasks, meetings, timer, Slack, the Focus switch and pinned MCP widgets.
- Main `Window`: `NavigationSplitView` with the sidebar sections **Agents, Inbox, Projects, Tasks, Calendar, Slack, Time, MCP, Plugins, Insights, Settings** (⌘1 to ⌘0 and ⌘,). It opens on the Inbox. A terminal drawer (⌘J) sits below.
- Global hotkey: recorded by the user in Settings, off by default.

Targets (all under `Sources/`):
| Target | Role |
|---|---|
| `Beth` | The app: SwiftUI views, coordinators, menu bar, terminal views |
| `BethCore` | Logic with no UI, unit tested: stores, API clients, Keychain, git, sessions, MCP, palette, Focus, Insights, connector |
| `BethCLI` | The `beth` command, a thin client of the app's local socket |

Areas inside `BethCore`: `Sessions` (transcript index, hooks, herdr, process detection), `Tasks` (GitHub, GitLab, Linear clients, editing, Start task), `Slack`, `TMetric`, `Calendar`, `Inbox`, `Git` and `Merge` (conflict resolver), `Mcp`, `McpAuth`, `McpDiscovery` and `CustomAccounts`, `Plugins`, `Palette`, `Voice`, `Focus`, `Insights`, `Connector`, `Helper`, `Uninstall`.

Dependencies (SPM): `SwiftTerm` for the terminal, and nothing else. The hotkey, MCP client, OAuth flow and launch at login (`SMAppService`) are built in.

## Add any MCP server (shipped)
Beth is an **MCP client**: the user plugs in any server, not just the built-in services (DECISIONS B22, B29, B38, B41, B45).
- **Add manually**: stdio (command + args + env) or Streamable HTTP (URL + headers or OAuth), or paste a `{"mcpServers": {…}}` block.
- **Discover**: a scan of the MCP servers already on the Mac, listed with source and type, tick to import:
  | Source | Files |
  |---|---|
  | Claude Code (every config folder) | `~/.claude.json` and `~/.claude*/.claude.json` |
  | Claude Code project files | `.mcp.json` in each repo under the projects folder |
  | Claude Code plugins | `.mcp.json` / `plugin.json` inside `~/.claude*/plugins/` |
  | Claude Desktop | `claude_desktop_config.json` |
  | Cursor | `~/.cursor/mcp.json` and `.cursor/mcp.json` in each repo |
- Dedupe by URL or command + args. Discovery never edits those files.
- Secrets in `env` and `headers` move to the Keychain; `${VAR}` placeholders resolve from the Keychain or the login shell environment at launch.
- Per server: enable or disable, Test (connect + `tools/list`), live status, OAuth login for remote servers.
- Every tool of every enabled server appears in ⌘K. A form is generated from the tool's input schema, the result is shown as formatted text with Copy and "Send to Claude". Destructive-looking tools ask first.
- Read-only tool calls can be pinned as widgets in the Inbox and menu bar, with a refresh interval and an optional "notify when the result changes".
- Not possible: claude.ai cloud connectors cannot be reused by another app.
- Built-in services use direct APIs (speed, rich UI); the MCP layer is the extension point for everything else.

## Review inboxes
- **PRs waiting for my merge** (shipped, DECISIONS B37): GitHub pull requests that are approved with green checks, shown in Tasks and counted in the menu bar. Beth never merges.
- **Linear issues that are ready for you**: not built. Idea: issues in a "ready" state with the linked PR, newest first.

## Remote connector (Beth as MCP server, shipped)
Generic since DECISIONS B72. Beth stays the manual workstation and the only home of its data; a remote MCP client (an AI assistant or bot) reaches it only through a small MCP server that Beth hosts. See DECISIONS B43, B44, B46.
- **Transport**: Streamable HTTP served on `127.0.0.1` only. The user runs their own tunnel and pastes its public `https` URL into Settings. Off by default.
- **Narrow tools only**: `get_agent_status`, `list_today` (read) and `add_task` (write, off by default). No generic file, shell or query tool.
- **Per-tool switches** in Settings → Remote connector.
- **Confirm before write**: every write call raises a notification (Approve / Reject); no reply or quiet hours means reject.
- **Auth**: bearer token generated by Beth, stored in the Keychain, rotatable. Rate limit. A local call log records tool, time and outcome, never the payload.
- **Privacy rule**: whatever a tool returns passes the client's servers.

## UX / UI design
Principles:
1. **Attention first.** The default screen is the *Inbox*: one ranked list of everything that needs the user, with one primary action per row on ↵. Done and snooze with `E` / `H`. Empty state: "All clear".
2. **One status language** (menu bar icon, rows, notifications): working (blue), waiting for reply (amber), needs permission (red), done unseen (green), idle (grey). Shape plus colour, never colour alone. The menu bar icon is a monochrome template icon when nothing needs you.
3. **Keyboard-first, mouse-complete.** ⌘K palette for all actions and MCP tools; `J/K` move, `↵` primary, `⌘↵` secondary, `S` start task, `T` timer, `/` filter, `⌘1` to `⌘0` sections, `⌘T` new terminal, `⌘J` terminal drawer.
4. **Native, not web-in-a-box.** `NavigationSplitView`, SF Symbols, system fonts and accent colour, light/dark, increased contrast, Reduce Motion, VoiceOver labels on every status.
5. **Layout.** Sidebar · list · detail. Time and Insights use two columns because they have no selectable items.
6. **Menu bar panel** (~360 pt): summary and waiting agents first, then only what is connected. Text buttons at the bottom.
7. **Calm notifications.** Grouped by source, actionable, quiet hours, mute for a while, per-section silencing.
8. **Trust.** Every write action (branch, status change, hook install, MCP write tool) shows what will happen and asks; destructive ones confirm.

## Claude Code plugins and skills (shipped, DECISIONS B42)
Beth shows and runs what Claude Code already has installed, for every config folder: plugins from marketplaces plus standalone skills.
- **Plugins section** (⌘9): name, version, marketplace, enabled per config folder, and what each contains. Details come from `claude plugin details`.
- **Run from Beth**: every plugin skill, slash command and standalone skill appears in ⌘K and by voice. Running opens a terminal tab in a chosen project with the command typed in.
- **Manage**: enable, disable, update, uninstall and install from known marketplaces, all through the `claude plugin …` CLI. Each action shows the command first.
- Plugin MCP servers are picked up by MCP Discover. Cursor extensions are out of scope.

## Voice commands (shipped, DECISIONS B52, B53, B83)
- **Push-to-talk**: hold a key (default right ⌥) or use the mic button. A capsule shows the live transcript.
- **On-device speech to text** with macOS `SpeechAnalyzer`; audio never leaves the Mac. English and German commands; other languages type text.
- A phrase is first matched locally against the palette ("open inbox", "start ABC-123", "jump to waiting agent", "start timer"). "Reply to <agent>: …" fills a confirm step. Anything unclear opens the palette with the words.
- Text goes into the focused Beth field or terminal instead when there is one. Return is never pressed.
- **Safety**: voice never runs a write action directly; it fills the same confirm step as the keyboard path.
- **Spoken alerts**: optional, off by default, quiet hours respected.

## Slack and Focus auto-reply (shipped, DECISIONS B36, B85, B88, B91)
- Unread direct messages and mentions, with optional message previews.
- Opening an item marks the conversation read in Slack when the token has the write scopes.
- **Focus auto-reply**: while on, new one-to-one messages get a short note sent as the user. The pronoun and the text are editable with a live preview; spoken reminders name who still waits. It stores only names and timestamps.

## Insights (shipped, DECISIONS B54, B90, B92)
Off by default. Suggestions from skills, AI sessions, git history and installed apps. It only suggests; nothing changes unless the user acts. Privacy Guard masks personal data locally before anything can be sent. Content sent to a model is shown and confirmed every time.

## Uninstall (shipped, DECISIONS B59)
Settings → General → Uninstall lists everything Beth added to the Mac, each with a checkbox, removes the checked items and moves the app to the Trash. Tokens in the Keychain stay.

## App icon
Original design (DECISIONS B10): ripples spreading from a glowing point, broken arcs in the status colours on a night-sky squircle. The menu bar uses a monochrome template version when calm and a coloured status icon when something needs the user.

## Agent waiting/working status (key feature)
Three sources merged by session id and folder:
1. **Claude Code hooks** (most reliable): installed into each config folder's `settings.json` with the user's approval (merge, backup, diff first). The hook script appends one line per event (never prompt text) to `events.tsv`, watched with FSEvents (DECISIONS B17, B18).
2. **herdr**: poll `herdr agent list` when herdr runs; "Jump to" focuses the pane.
3. **Process fallback**: `ps` + `lsof` for sessions with neither.
A notification fires when a session flips to waiting or needs permission (debounced). History comes from transcript indexing (title, project, branch, last message, search). Resume and fork open in Beth's terminal or in herdr.

## "Start task" flow (GitHub issue, GitLab issue or Linear issue)
1. Pick the repo (from the remote URL, or a Linear team to repository mapping in Settings → Tasks).
2. Create a branch from the remote's base branch, or a worktree. Never touch a dirty tree without asking.
3. Start the timer with the task name and link, when a timer is linked.
4. Mark the item started (Linear state, or a label on GitHub and GitLab).
5. Open Claude in Beth's terminal, or in a herdr tab, with the issue as the first prompt.
Beth shows the plan first and waits for a confirm (DECISIONS B33, B75, B76).

## Terminal helper
Built-in terminal (SwiftTerm, login shell) in a bottom drawer with tabs. The `beth` command ships in the app bundle and talks to the running app over a local Unix socket: `beth agents | tasks | start <ID> | jump <name> | timer | slack | open <project>`. Free-text "Ask Claude" from the palette opens Claude in a new tab after showing the question (DECISIONS B40).

## Notifications
`UNUserNotificationCenter` with actions: agent waiting or needs permission, new assignment, Slack message or mention, meeting reminder (Join, Snooze), pinned MCP widget changes, remote connector approvals. Per-source switches, quiet hours, mute for a while and per-section silencing in Settings → Notifications. Not built: timer-running alerts.

## Calendar reminders (shipped, DECISIONS B26)
Meetings come from EventKit (calendar accounts added in System Settings). Settings → Calendar turns on reminders, picks calendars and the lead time. A notification offers Join and Snooze. The menu bar shows the next meeting and today's list; the Calendar section shows today and tomorrow.

## Credentials (Settings → Accounts)
Stored in the Keychain only, together in one item (DECISIONS B35). GitHub token (fine-grained with issues, pull requests and metadata; Issues write for edits; a classic token with `notifications` for comments), GitLab token (`read_api`, `api` for edits), Linear personal API key, Slack user token (`im:read`, `mpim:read`, `channels:read`, `groups:read`, `search:read`, `users:read`; `im:history` and `mpim:history` for previews; `im:write`, `mpim:write`, `channels:write`, `groups:write` to mark read; `chat:write` for Focus auto-reply). TMetric connects through its MCP server. Each has a Test button.

## Models
Beth adds no `--model` and uses the user's Claude Code default (DECISIONS B71). Settings → Models has two optional overrides: launched sessions and background runs. The advisor/worker split in `AGENTS.md` describes how Beth is built, not how the app behaves.

## Execution phases (all shipped unless noted)
0. **Design** mockups.
1. **Skeleton**: SwiftPM project, app-bundle script, menu bar and window, Keychain, notifications, launch at login.
2. **Projects + Terminal**: repo and branch scan, SwiftTerm tabs.
3. **Sessions**: transcript indexer, hooks installer, herdr poller, badges and notifications.
4. **Tasks**: GitHub, GitLab and Linear, Start task, TMetric timer.
4b. **Calendar reminders.**
5. **Slack**: unread messages and mentions, later mark-read and Focus auto-reply.
6. **Helper + MCP**: `beth` CLI, ⌘K palette, MCP client, OAuth, pinned widgets.
6a. **Plugins and skills.**
6b. **Voice.**
7. **Polish**: global hotkey, badge counts, signing, `make dmg`. In-app updates with a Stable and a Beta channel (B94). Not built: a Homebrew cask.
8. **Remote connector.**
9. **Insights, Privacy Guard and Uninstall.**

## Open risks
- A Slack user token may need workspace-admin approval; the app works without it.
- The Claude transcript JSONL format is undocumented and can change; the parser stays tolerant.
- Editing `settings.json` hooks in several config folders: merge, back up first, show the diff before writing.
- Stdio MCP servers run as child processes of Beth and must be killed and restarted cleanly.
- Exposing Beth on a URL widens the attack surface: off by default, loopback only, token auth, rate limit, write tools off until enabled.

## Verification
- `make check` (format lint, no-comments check, parameter-count check, security invariants, build, tests). Unit tests use Swift Testing with recorded JSON fixtures and fakes; they need no network, tokens or real accounts.
- `make app` builds `build/Beth.app`; `make install` copies it to `~/Applications` and opens it.
- Manual checks per phase (results in [`MANUAL_CHECKS.md`](MANUAL_CHECKS.md)):
  - Start `claude` in a terminal and in herdr: it shows as working, flips to waiting with a notification.
  - Start a task from an issue: branch created, timer running, terminal tab with Claude open.
  - A Slack message shows as unread and notifies.
  - `beth agents` lists the same agents as `herdr agent list`, plus sessions outside herdr.
  - MCP: import a server from a Claude Code config, Test it, run a tool from ⌘K, pin it.
  - Keyboard-only pass through Inbox, Start task, terminal and back; check light/dark, Increase Contrast and VoiceOver.
