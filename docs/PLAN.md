# Plan: "Beth" — personal macOS command-center app

## Context
A developer works across GitHub and/or GitLab, Linear, Slack, TMetric, dozens of repos in a projects folder, and many Claude Code sessions (in herdr and plain terminals). Today that means juggling apps, transcript scripts and `herdr agent list` to see which agent waits for them. Goal: one native Mac app (menu bar + full window) that lists all their work, shows which Claude sessions are waiting vs working, starts a task with one click, has a built-in terminal with a helper, and sends desktop notifications.

Decisions made: **menu bar + full window**, **native Swift/SwiftUI**, **direct APIs with tokens (Keychain)**, **Slack = unread DMs + mentions (read-only)**.

Background:
- herdr (terminal multiplexer for agents): `herdr agent list` returns JSON with `agent_status` (`idle|working|blocked|done`), `cwd`, `pane_id`, `terminal_title`; `herdr agent focus|prompt|read` exist.
- Claude Code keeps transcripts in `<config dir>/projects/*/*.jsonl`. Config dirs are `~/.claude` plus any `~/.claude-<name>` used with `CLAUDE_CONFIG_DIR`. Open sessions can be found with `ps` + `lsof` (cwd), and `claude --resume <id>` reopens one.
- TMetric: Beth talks to the user's local TMetric MCP server (stdio, run with `node`) instead of the raw API; see DECISIONS B28.
- Code hosts: GitHub (github.com or Enterprise, REST v3 / GraphQL) and GitLab (gitlab.com or self-hosted, REST v4), one or both at once, base URLs in Settings. Linear: GraphQL. Slack: Web API.

## Architecture
SwiftUI app, `LSUIElement` + optional Dock icon toggle.
- `MenuBarExtra(.window)` — compact panel: Waiting agents, My tasks (top 10), unread Slack, active TMetric timer, "Open Beth".
- Main `Window` — `NavigationSplitView` sidebar: **Inbox**, **Tasks**, **Agents**, **Projects**, **Slack**, **Time**, **Settings**; bottom/right pane = **terminal** (tabs).
- Global hotkey (e.g. ⌥Space) toggles window.

Modules (Swift packages inside the project, one folder each under `Beth/Sources/`):
| Module | Role |
|---|---|
| `Core` | `Store` (@Observable), polling scheduler, `KeychainStore`, `NotificationCenter` wrapper (UNUserNotificationCenter w/ actions), settings |
| `Integrations/CodeHost` | one `CodeHost` protocol with GitHub and GitLab clients: assigned issues, PRs/MRs to review and assigned, notifications/todos, CI status. Either or both enabled; a repo's remote URL picks the host. |
| `Integrations/Linear` | GraphQL `viewer.assignedIssues` (not done), notifications |
| `Slack` | `users.conversations(im,mpim)` + `conversations.info` unread counts + `conversations.history` previews, `search.messages "<@me>"`, `users.info` names; deep-link `slack://channel?team=T&id=C` or the https permalink. See DECISIONS B36 |
| `Integrations/TMetric` | active timer, start/stop timer, today's total, all through the TMetric MCP server (`McpClient` + `TMetricService`) |
| `Sessions` | Claude history index , live status (herdr + hooks + ps/lsof) |
| `Projects` | scan `~/Projects/*` git repos: current branch, local branches, worktrees, dirty state, ahead/behind (`git` via `Process`), FSEvents refresh |
| `Terminal` | SwiftTerm `LocalProcessTerminalView` tabs, launch shell / `claude` / `herdr` in a cwd |
| `Helper` | terminal helper commands + Claude-backed "do anything" |

| `MCP` | MCP client manager: server registry, stdio/HTTP connections, OAuth, tool catalog, pinned widgets |

Dependencies (SPM): `SwiftTerm` (terminal), `KeyboardShortcuts` (hotkey), `modelcontextprotocol/swift-sdk` (MCP). Launch at login via built-in `SMAppService`. No others.

## Add any MCP server (new requirement)
Phase 6 step 1 shipped: the MCP section lists the enabled custom servers (stdio and HTTP) with live status, tool browsing, a form generated from each tool's input schema, risk-based confirmation and results (DECISIONS B38). MCP tools run from the command palette, results can be sent to Claude, and read-only tools can be pinned as widgets in the Inbox and menu bar (DECISIONS B41).
Beth is also an **MCP client** — the user can plug in any server, not just the built-in five.
- Library: official `modelcontextprotocol/swift-sdk` (stdio + Streamable HTTP transports). Verify current class names and OAuth hooks at the pinned version before Phase 6; remote-server OAuth was missing, so Beth implements the MCP auth flow (discovery → PKCE in `ASWebAuthenticationSession` → token in Keychain) itself. Shipped (DECISIONS B45).
- **Manual add exists early**: Settings → Accounts → Custom already stores custom MCP servers (stdio or Streamable HTTP, secrets in the Keychain) and tests them with a minimal handshake (DECISIONS B22); Phase 6 builds the full client and the Settings → MCP servers view on top of that list.
- **Settings → MCP servers** has two ways in:
  - **Add manually**: stdio (command + args + env) or HTTP/SSE (URL + headers or OAuth). Also "Paste JSON": accepts a `{"mcpServers": {…}}` block or a single server entry as copied from any README.
  - **Discover** (lands early, with the custom accounts: Settings → Accounts → Custom → "Discover…", plus a one-time banner on first launch, see DECISIONS B29): a scan that finds every MCP server already configured on the Mac and lists them with source, type and name; tick to import. Sources scanned:
    | Source | Files |
    |---|---|
    | Claude Code (every config folder) | `~/.claude.json` and `~/.claude*/.claude.json`: top-level `mcpServers` + `projects.<path>.mcpServers` |
    | Claude Code project files | `.mcp.json` in each repo under the projects folder |
    | Claude Code plugins | `.mcp.json` / `plugin.json` `mcpServers` inside `~/.claude*/plugins/` |
    | Claude Desktop | `~/Library/Application Support/Claude/claude_desktop_config.json` |
    | Cursor (global) | `~/.cursor/mcp.json` |
    | Cursor (project) | `.cursor/mcp.json` in each repo under the projects folder |
  - **Dedupe**: the same server in several files (matched by URL, or command + args) shows once with all its sources listed; name clashes get the source as suffix.
  - **Secrets on import**: values named like TOKEN, KEY, SECRET, PASSWORD or AUTHORIZATION in `env`/`headers` move to the Keychain and the stored config keeps a reference; `${VAR}` / `${env:VAR}` placeholders (Cursor/Claude syntax) are kept and resolved from the Keychain or the login shell environment at launch.
  - **Read-only scan**: discovery never edits those files. Re-scan button now; a "new server found in Cursor" notice when a watched file changes (FSEvents) comes later.
  - Then per server: enable/disable, "Test" (connect + `tools/list`), live status dot, stderr log. Secrets in env/headers → Keychain, never in plain config.
- Optional "Also add to Claude Code" toggle → writes the same server into the chosen `~/.claude*/.claude.json` (backup + diff first), so terminal Claude sees it too.
- **Use**: every tool of every enabled server appears in ⌘K ("GitLab: list_merge_requests…"); a form is generated from the tool's JSON input schema; result shown as formatted JSON/markdown with Copy / "Send to Claude in terminal". Destructive-looking tools (annotations `destructiveHint`, or names `delete_*`, `save_*`) need a confirm.
- **Pin as widget**: any read-only tool call (e.g. `tmetric_get_active_timer`) can be pinned to Inbox/menu bar with a refresh interval and optional "notify when result changes".
- Not possible: claude.ai cloud connectors (Linear/Slack in claude.ai) can't be reused by another app; Beth connects to those services' own remote MCPs/APIs with its own login.
- Built-in integrations stay on direct APIs (speed, rich UI); the MCP layer is the extension point for everything else.

## Review inboxes
- **PRs waiting for my merge**: GitHub pull requests on my repos that are open, not draft, and request my review or are assigned to me, with CI status and approvals. Row actions: Open, Copy link. Beth never merges.
- **Linear issues that need me**: issues labeled "Needs: the maintainer" or in the "Ready to merge" state, newest first, with the linked PR when there is one. Row actions: Open, Start task.
- Both show counts in the menu bar panel and notify once per new item.
- Inbox status: the GitHub part ships in the Inbox section (B37). The Linear part is deferred.

## Remote connector (Beth as MCP server)
This was first called the Grok Bot connector; it is now generic (DECISIONS B72).
Beth stays the manual workstation and the only home of its data. A remote MCP client (an AI assistant or bot) is the automatic side (routines, triage, drafts) and reaches Beth only through a small MCP server that Beth hosts. Today Beth is an MCP client only; this adds the server side.
- **Transport**: Streamable HTTP endpoint served by Beth (remote connectors need a public address). Needs a reachable URL (tunnel or own server); off by default, toggle in Settings → Remote connector.
- **Packaging**: register as a custom connector in the client, or later as a plugin that bundles the MCP server plus skills.
- **Narrow tools only**: e.g. `add_task`, `list_today`, `get_agent_status`. No generic file, shell, or query tool.
- **Per-tool scopes**: each tool is marked read or write and can be switched on or off on its own in Settings. Write tools are off by default.
- **Confirm before write**: every write call raises a Beth notification (Approve / Reject) and waits; no reply means reject.
- **Auth**: bearer token generated by Beth, stored in the Keychain, rotatable; every call logged locally (tool, time, allowed or rejected), never the payload.
- **Privacy rule**: whatever a tool returns passes the client's servers (chat history, maybe bot memory).
- **Later, optional**: a bot-communication map view using the open JSON Canvas format. Fit not decided.
- **Open**: how each client installs a custom connector or plugin is not yet researched.
- **Step 1 shipped** (B43): loopback-only HTTP server with token auth, rate limit, call log and approval gate, and the read tools `list_today` and `get_agent_status`. `add_task` was built in step 2.
- **Step 2 shipped** (B44): `add_task` into Beth's local task list, behind approval.

## UX / UI design
Research summary (sources in chat): Apple's macOS 26 "Liquid Glass" = glass only on the navigation layer floating over content (sidebar, toolbars, menu bar panel), content stays solid; menu bar extras get it automatically when built with Xcode 26. Best-in-class work tools (Linear, Superhuman, Raycast) are keyboard-first with one ⌘K palette reachable everywhere, single-letter mnemonics, dense but calm lists. Agent managers (Conductor, Claude Squad, Nimbalyst) organise around per-task workspace + branch + diff; none put "who's waiting for me" first — that's Beth's angle.

Principles:
1. **Attention first.** The default screen is *Inbox*: one ranked list of everything that needs the user — agents waiting/blocked (top, amber), review requests, new assignments, Slack mentions, failed pipelines. Each row has one primary action (Reply / Jump / Start / Open) on ↵. Done/snooze with `E` / `H` (Superhuman-style). Empty state = "All clear".
2. **One status language everywhere** (menu bar icon, rows, terminal tabs, notifications): ● working (blue, subtle pulse), ◐ waiting for reply (amber), ▲ needs permission/blocked (red-orange), ✓ done unseen (green), ○ idle (grey). Shape + colour, never colour alone.
3. **Keyboard-first, mouse-complete.** ⌥Space opens Beth; ⌘K palette for all actions + MCP tools; `J/K` move, `↵` primary, `⌘↵` secondary, `S` start task, `T` timer, `/` filter, `⌘1…8` sections, `⌘T` new terminal, `⌘J` toggle terminal. Every shortcut shown in palette and tooltips.
4. **Native, not web-in-a-box.** SwiftUI `NavigationSplitView` with glass sidebar; SF Symbols; system fonts (SF Pro, SF Mono for terminal/IDs); system accent colour; full light/dark + increased-contrast; respects Reduce Motion/Transparency; VoiceOver labels on every status.
5. **Layout.** Three columns: sidebar (sections + live counts) · list · detail. Terminal is a bottom drawer (⌘J) that can be popped to its own tab/window; tabs show project, branch and agent status dot. Detail of a task shows issue, linked MR/pipeline, branch, agent session, timer — the "one place" view.
6. **Menu bar panel** (~360pt wide): status summary line (e.g. "2 waiting · 3 working · timer 1:12 ABC-123"), Waiting agents, Next tasks (5), Slack unread, quick "New terminal". Icon shows a dot only when something needs the user. Avoid hover-only actions (known Tahoe bug with `onHover` in window-style MenuBarExtra lists).
7. **Calm notifications.** Group by source (thread identifiers), actionable buttons, no noise while the user is typing in that same agent's terminal, quiet hours, digest option for Slack.
8. **Trust.** Every write action (branch, status change, hook install, MCP write tool) shows what will happen; destructive ones confirm; an Activity log lists everything Beth did.

Design deliverables (Phase 0, before code): a clickable HTML mockup (published as a private artifact) of Inbox, Task detail + terminal drawer, Agents, MCP settings, menu bar panel, in light and dark — the user reviews, then SwiftUI follows it.

## Claude Code plugins and skills
Beth shows and runs what Claude Code already has installed, for every config folder (`~/.claude`, `~/.claude-<name>`, …): plugins from marketplaces plus standalone skills in `~/.claude*/skills/`.
- **Plugins view** (sidebar section "Plugins"): list from each folder's `plugins/installed_plugins.json` + the plugin's manifest in `plugins/cache/<marketplace>/<plugin>/<version>/`: name, version, marketplace, enabled per config folder, and what it contains (skills, slash commands, agents, hooks, MCP servers). Details come from `claude plugin details <name>` (includes token cost).
- **Run from Beth**: every plugin skill / slash command and every standalone skill appears in ⌘K and by voice ("run sprint planning"). Running opens a terminal tab in the chosen project with `claude --model <advisor>` started on the right `CLAUDE_CONFIG_DIR` and the command typed in (`/plugin:command args`), so it runs exactly like it would in Claude Code. Arguments are asked for first if the command declares them.
- **Manage**: enable / disable / update / uninstall and install from known marketplaces, all through the `claude plugin …` CLI (Beth never edits plugin files itself). Each action shows the command first and its output after. `claude plugin configure` for plugins with options.
- **Plugin MCP servers**: picked up by MCP Discover (source "Claude Code plugin"), usable in Beth's own MCP layer.
- **Marketplace browser**: lists plugins from `known_marketplaces.json` with install buttons.
- Built as its own step (see DECISIONS B42): index, Plugins section (⌘9), run sheet, palette items, `claude plugin` manage actions; voice waits for the voice step.
- Cursor extensions are out of scope (they are VS Code extensions, not usable outside Cursor); Cursor MCP servers are covered by Discover.

## Voice commands
- **Push-to-talk**: hold a global hotkey (default: hold Right ⌥) or click the mic in the menu bar panel / ⌘K palette. A small floating capsule shows the live transcript and a level meter. Release → run.
- **Speech to text on the device**: macOS 26 `SpeechAnalyzer` + `SpeechTranscriber` (Speech framework), so audio never leaves the Mac. English + German. Fallback: `SFSpeechRecognizer` with `requiresOnDeviceRecognition`.
- **What a phrase does** (in order):
  1. Known commands, matched locally, no model: "open inbox", "start ABC-123", "jump to the waiting agent", "start timer" / "stop timer", "new terminal in my-project", "open Slack mentions".
  2. "Reply to <agent>: …" / "tell <agent> …" → sends the text to that Claude session (`herdr agent prompt` or Beth's own terminal).
  3. Anything else → handed to the advisor (Opus 5.5) in a terminal tab as a prompt, shown first with ↵ to send / Esc to cancel.
- **Dictation into the terminal**: when the terminal has focus, push-to-talk types the transcript at the cursor instead of running it.
- **Safety**: voice never runs a write action directly; it fills the same confirm step as the keyboard path.
- **Optional spoken replies**: read short notifications aloud ("ABC-123 agent is waiting") with `AVSpeechSynthesizer`, off by default, respects quiet hours.
- Permissions: microphone + speech recognition (`NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`), asked the first time voice is used, not at launch.
- Settings → Voice: hotkey, language, "run commands" vs "dictate only", spoken replies on/off.

## App icon
Original design, no copied artwork: the repo is public and the app will be shared, so a character's design from an existing anime (e.g. the Rinnegan from *Naruto*) can't be used. Direction (inspired by the "sees everything" idea, not by any character's look): ripples spreading from a single glowing point, like a drop in still water: open, broken arcs (not closed rings, no eye shape, no iris/pupil, no tomoe) that thicken where an agent needs attention. Arcs use the status colours (working blue, waiting amber, done green) on a deep night-sky squircle. Reads as "signals reaching you", and the arcs double as a live status motif in the menu bar. Built as an Icon Composer / layered `.icns` that works with macOS 26 Liquid Glass (light, dark, tinted), plus a monochrome SF-Symbol-style template image for the menu bar (dot added when something needs the user). 2–3 variants go into the Phase 0 mockup to pick from.

## Agent waiting/working status (key feature)
Three sources merged by session id / cwd:
1. **Claude Code hooks** (most reliable, works outside herdr): install into each `~/.claude*/settings.json` (with the user's approval, merge not overwrite) hooks for `SessionStart`, `UserPromptSubmit` → working, `Notification` (permission/idle prompt) → **waiting**, `Stop` → **waiting for reply**, `SessionEnd` → closed. Hook = tiny script `~/Library/Application Support/Beth/hook.sh` appending one TSV line (epoch, event, `session_id`, notification type, transcript path; never prompt text) to `events.tsv`; app watches with FSEvents (see DECISIONS B17).
2. **herdr**: poll `herdr agent list` (every 3s, only if `herdr status` says server running) → status + `pane_id`; "Jump to" = `herdr agent focus <pane>` + activate Ghostty.
3. **Process fallback**: port `openIds()` (ps + lsof cwd) for sessions with neither.
Notification fires when a session flips to waiting/blocked (debounced, click → focus pane or open in Beth terminal).

History list = transcript indexing (title, project, branch, tokens, last message, search). Resume/fork opens in Beth's terminal (`claude --resume <id>` with right `CLAUDE_CONFIG_DIR`) or in herdr.

## "Start task" flow (GitHub issue, GitLab issue or Linear issue)
1. Pick repo (auto-suggest from the GitHub/GitLab project via the repo's remote URL, or a Linear team→repo mapping in Settings).
2. Create branch `<type>/<ID>-<slug>` from fresh `origin/master` (or a git worktree — setting), never touch dirty trees without asking.
3. Start TMetric timer with task name `ID title` (+ link).
4. Move issue to "In progress" (Linear state, GitLab label, or GitHub label/project status, per the team's conventions, configurable).
5. Open terminal tab in repo running `claude` with an initial prompt containing the issue link + description (or in a new herdr tab via `herdr` CLI — setting).

## Terminal helper
Built-in terminal (SwiftTerm, zsh login shell). Helper = a command palette (⌘K) above the terminal plus a `beth` CLI shipped in the app bundle and added to PATH:
- `beth tasks | start <ID> | agents | jump <name> | timer start/stop | slack | open <project>` — talks to the app over a local Unix socket.
- Free-text "do anything": runs `claude` in the current tab cwd (interactive) — Claude already has all MCPs (GitLab, TMetric, Linear), so complex actions go through it. This covers "do all interaction in one app".

## Notifications
UNUserNotificationCenter with categories/actions: agent waiting (Jump / Reply), new assigned GitHub/GitLab/Linear issue (Start / Open), Slack DM/mention (Open in Slack), MR review requested, pipeline failed on my MR, TMetric timer running > N h / no timer during work hours. Per-source toggles + quiet hours in Settings.

## Calendar reminders
Meetings come from EventKit (Outlook/Exchange and Google accounts added in System Settings → Internet Accounts), see DECISIONS B26. Settings → Calendar turns on "Remind me of meetings" (access is requested then, not at launch), picks calendars grouped by account, the lead time (1/2/5/10/15 min, default 5) and optional time-sensitive reminders. A notification "<title> in 5 min" with time range and calendar name offers Join (Teams, Meet, Zoom, Webex, Slack huddle, Around) and Snooze 1 min. The menu bar panel shows a "Next meeting" row (within 60 min, with Join) and a Today list (max 5); the main window has a Calendar section with today and tomorrow. Fallback for calendars only in the Outlook app: Microsoft Graph or Google Calendar API (not built).

## Credentials (Settings → Accounts)
Stored in Keychain only: GitHub fine-grained PAT (issues, pull requests, metadata: read; write only for state changes), GitLab PAT (`read_api`, `api` for state changes), Linear personal API key, Slack user token (`im:read`, `mpim:read`, `channels:read`, `groups:read`, `search:read`, `users:read`, plus `im:history` and `mpim:history` for message previews — needs a Slack app; may require workspace admin approval), TMetric connects through its MCP server (picked from Beth's MCP servers, imported from Claude Code or added manually; its `TMETRIC_API_TOKEN` lives in the Keychain). Each with a "Test connection" button.

## Model routing (default)
Opus 5.5 is the **advisor**: it starts every process, plans, splits the work into steps and hands them out.
| Role | Model | ID | Used for |
|---|---|---|---|
| Advisor / planner | Opus 5.5 | `claude-opus-5-5` | Start of every task: plan, break down, delegate, review results |
| Worker | Sonnet 5.5 | `claude-sonnet-5-5` | Coding and writing steps handed off by the advisor |
| Bulk | Haiku 5.5 | `claude-haiku-5-5` | Cheap high-volume jobs: sorting, triage, pulling data out of text |
| Escalation | Fable 5.2 | `claude-fable-5-2` | Only when Opus gets a big plan wrong (large refactor, multi-day task) |

Applies to:
- **Building Beth**: each phase starts with Opus 5.5 planning; implementation steps go to Sonnet 5.5 subagents; Haiku 5.5 for bulk work (e.g. sorting fixtures, extracting API field lists); Fable 5.2 only on explicit escalation.
- **Inside Beth**: "Start task" and "do anything" launch `claude --model claude-opus-5-5` as the advisor. Settings → Models holds the four roles (editable, these as defaults); Haiku 5.5 is the default for in-app bulk jobs (e.g. summarising Slack mentions, ranking the Inbox) if those get added. An "Escalate to Fable" action on a session restarts it with `--model claude-fable-5-2` (`--resume`), only on the user's click.
- Model IDs live in one config file, so a new model generation is a one-line change.

Note: this split is our own choice based on how Anthropic describes each model, not an Anthropic-recommended setup.

Update: this split describes how Beth is built. Inside the app, Beth now adds no `--model` and uses the user's Claude Code default. Settings → Models has two optional overrides, for launched sessions and for background runs (DECISIONS B71).

## Execution phases (each ends runnable)
0. **Design**: clickable HTML mockup → the user signs off on layout, status language, shortcuts.
1. **Skeleton**: SwiftPM project + app-bundle script (no Xcode project generator installed) in `~/Projects/beth`, menu bar + window, Keychain settings, notifications permission, launch-at-login, git init.
2. **Projects + Terminal**: repo/branch scan, SwiftTerm tabs, open-terminal-in-project.
3. **Sessions**: transcript indexer, hooks installer, herdr poller, waiting/working badges + notifications. *(highest value — do early)*
4. **Tasks**: GitHub and/or GitLab + Linear lists, unified Tasks view, "Start task" flow, TMetric timer.
4b. **Calendar reminders**: EventKit source, meeting link extraction, reminder scheduler, notifications with Join/Snooze, menu bar "Next meeting" and Today, Calendar sidebar section and Settings tab.
5. **Slack**: unread DMs/mentions.
6. **Helper + MCP**: `beth` CLI + socket, ⌘K palette, Claude "do anything", MCP servers (add/import/OAuth, tools in palette, pinned widgets).
6a. **Plugins & skills**: plugin/skill index per config folder, Plugins view, run from ⌘K/voice in a terminal tab, manage via `claude plugin` CLI, marketplace browser.
6b. **Voice**: push-to-talk capsule, on-device transcription, command matcher, reply-to-agent, dictation into terminal, optional spoken notifications.
7. **Polish**: global hotkey, menu-bar badge counts, signing (local ad-hoc / Developer ID), `.dmg` or `brew` local cask. Shipped: hotkey, badge, ad-hoc and Developer ID signing, `make dmg` (DECISIONS B50). Not built: the cask.
8. **Remote connector**: MCP server in Beth (HTTP, token auth), Settings → Remote connector with per-tool read/write toggles, confirm-before-write notifications, local call log, first two read tools, then `add_task` behind confirm.

## Open risks
- Slack user token may need workspace-admin approval → Slack phase may slip; app works without it.
- Claude transcript JSONL format is undocumented and can change (keep the parser tolerant).
- Editing `settings.json` hooks in 3 config dirs — must merge, back up first, and show diff before writing.
- MCP Swift SDK is young (≈0.12.x); remote OAuth was missing → own implementation, shipped (DECISIONS B45). Stdio servers run as child processes of Beth (must be killed/restarted cleanly).
- Accessibility/Automation permissions needed to focus Ghostty/herdr panes.
- Exposing Beth on a URL widens attack surface: server off by default, token auth, rate limit, write tools off until enabled per tool.

## Verification
- Unit tests (XCTest) for: transcript parser (synthetic fixtures), hook event reducer (working→waiting transitions), branch-name slugger, each API client against recorded JSON.
- Manual end-to-end per phase: `xcodebuild -scheme Beth build` then run;
  - Start a `claude` session in Ghostty and in herdr → appears as Working; let it finish → flips to Waiting + notification; click → focuses pane.
  - Pick a real Linear issue (ABC-…) → Start → branch created, TMetric timer running (check via `tmetric_get_active_timer`), terminal tab with claude open.
  - Send yourself a Slack DM → shows unread + notification.
  - `beth agents` in the built-in terminal lists the same as `herdr agent list`.
  - MCP: import GitLab + TMetric from a Claude Code `.claude.json` → both "connected"; ⌘K → `tmetric_get_active_timer` returns the same as Claude's tool; pin it → widget refreshes. Add a remote OAuth MCP (e.g. Linear's) → browser login → tools listed.
  - Design: keyboard-only pass through Inbox → Start task → terminal → back, no mouse; check light/dark, Increase Contrast, VoiceOver reads agent status.
