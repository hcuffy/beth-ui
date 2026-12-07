# Beth manual

Beth is a small app for your Mac. It lives in the menu bar, and it can also open a full window. The idea is simple: keep your coding day in one place, instead of jumping between lots of apps.

This manual describes what you can do today. Near the end is a short list of things that are still being built. The full plan is in [`docs/PLAN.md`](PLAN.md).

If you change something a person can see in the app, update this page in the same change, using the same plain language.

## Install and first run

Beth is not in the App Store yet. You build it on your Mac.

You need:

- macOS 26 or newer
- Apple's command line tools for Xcode 26. In Terminal, run `xcode-select --install` if they are not already installed.

Then, in the Beth folder:

```sh
git config core.hooksPath .githooks
sh scripts/createStarterLeakcheck.sh
make install
```

That builds the app, copies it to `~/Applications/Beth.app`, and opens it. A Beth icon appears in the menu bar, near the clock.

The first two commands are for people who work on the code. They turn on a safety check that looks for secrets before a commit is saved. If you only want to run the app and those steps are already done, `make install` is enough.

A one-time extra step is worth doing. Run `sh scripts/createDevSigningIdentity.sh`. macOS will ask for your password so it can trust a local "Beth Dev" certificate. After that, each rebuild keeps the permissions you already granted, such as calendar access and saved tokens. Without this, macOS may treat every new build as a different app and ask again.

You can also download a ready disk image, `Beth-<version>.dmg`, from the GitHub Releases page of the project. The README explains how to open it the first time.

To hand Beth to someone else, `make dmg` builds a disk image in the `dist` folder. Open it and drag Beth to Applications. The image is not signed by Apple, so macOS may warn the first time it opens.

To quit, use Quit in the menu bar panel, or Quit Beth in the window toolbar, or press ⌘Q.

To remove Beth, quit it, then delete `~/Applications/Beth.app`. Your tokens stay in Keychain Access until you delete them. See [Settings, accounts and secrets](#settings-accounts-and-secrets).

## The menu bar and the window

Click the Beth icon in the menu bar to open a compact panel. Agents always come first. Below them, the panel shows only what you have connected:

- How many Claude Code sessions are working or waiting, and the ones waiting for you
- A line with how many Inbox items need you
- Tasks that need attention, and pull requests waiting for your merge
- Your next meeting, with a Join button when Beth finds a meeting link, and today's remaining meetings
- Your TMetric timer, with Start and Stop
- Unread Slack messages
- Pinned MCP widgets

A number next to the menu bar icon shows how many Inbox items need you. It is hidden when there are none, and shows "99+" above 99.

From the panel you can Open Beth, open the command palette, open a new terminal, open Settings, or quit. These buttons sit in two rows at the bottom of the panel. Click a waiting session to jump to it.

Open Beth to get the full window. Beth opens on Agents. The sidebar only shows a section once its service is set up. Agents, Inbox, Projects, Plugins and Settings are always there.

| Section | Shortcut | Shown when | What you see |
| --- | --- | --- | --- |
| Agents | ⌘1 | Always | Your Claude Code sessions and their status |
| Inbox | ⌘2 | Always | Everything that needs you, in one list |
| Projects | ⌘3 | Always | Git repositories in your projects folder |
| Tasks | ⌘4 | A GitHub, GitLab or Linear token is saved | Issues, pull requests and review requests |
| Calendar | ⌘5 | Meeting reminders are on and calendar access is allowed | Today's and tomorrow's meetings |
| Slack | ⌘6 | A Slack token is saved | Unread direct messages and mentions |
| Time | ⌘7 | TMetric is linked to an MCP server | Your TMetric timer |
| MCP | ⌘8 | At least one MCP server is turned on | Your MCP servers and their tools |
| Plugins | ⌘9 | Always | Claude Code plugins and skills |
| Insights | ⌘0 | Productivity insights are on | Suggestions to save time |
| Settings | ⌘, | Always | All of Beth's settings |

The shortcuts stay the same even when a section is hidden. If a section disappears while you are looking at it, Beth goes back to Agents.

The window toolbar has the command palette (⌘K), New terminal (⌘T), Settings (⌘,) and Quit Beth.

By default Beth stays in the menu bar and does not show a Dock icon. Turn on "Show Dock icon" in Settings → General if you want one. You can also turn on "Launch at login" so Beth starts when you log in.

## Global hotkey

You can show or hide Beth from any app with one key combination. Turn it on in Settings → General, under Global hotkey, and pick ⌥ Space or ⇧⌘ Space. It is off by default, because ⌥ Space normally types a special space character.

The hotkey brings the main window to the front. If the main window is already in front, it hides Beth. If macOS or another app already uses the combination, Beth says so.

## Command palette

Press ⌘K, or use the palette button in the toolbar or the menu bar panel. Type a few letters to find:

- A section to go to
- Actions, such as a new terminal tab, show or hide the terminal, refresh tasks, Settings, or voice input
- A live agent to jump to, or "Jump to waiting agent", which picks the one that needs you most
- A task to start or open
- A project to open a terminal or Claude in
- An MCP tool to run, or a pinned widget to refresh
- A plugin command or skill to run

Use ↑ and ↓ (or ⌃N and ⌃P) to move, ↵ to run, and Esc, the close button or a click outside to close it. Each row shows its shortcut.

If nothing fits, the last row is "Ask Claude" with what you typed. Beth first shows the question, the folder and the model, and waits for a second ↵. Then it opens Claude with that question in a new terminal tab.

## Claude Code sessions

Beth looks for Claude Code sessions across your usual config folders. That includes the default `~/.claude` folder and any extra folders named like `~/.claude-something`.

Each session has a status:

- Working: Claude is busy.
- Waiting for your reply: Claude has stopped and needs you.
- Needs permission: Claude is waiting for you to allow something.
- Done, not yet seen: the session finished and you have not opened it yet.
- Idle: nothing is happening.
- Not running: the session is in the history, but it is not open right now.

The menu bar icon gets more urgent when a session needs you. The Agents list shows a badge for those. Open a session to see its folder, branch, config folder, and the last message from Claude.

From a session you can:

- Jump to pane, if the session is running in a herdr pane. Herdr is a tool that keeps several agent terminals in one window. Beth uses it when it is installed.
- Resume in Beth, which reopens the session in Beth's own terminal.
- Fork in Beth, which starts a copy of the session so you can try a different path.

Beth can also notify you when an agent needs you. This is on by default. You can turn it off in Settings → Agents.

For the most accurate status, install Beth's hooks in Settings → Agents. A hook is a small helper that Claude Code runs when something happens, so Beth hears about it right away. Beth shows you the exact change, makes a backup first, and waits for you to confirm. Without hooks, Beth still tries to guess the status from herdr and from which processes are running, but that can lag.

If you have not allowed notifications yet, go to Settings → General and click Allow notifications. You can send a test notification from the same place.

## Inbox

The Inbox gathers everything that needs you, most urgent first:

- Agents that need permission or wait for your reply
- Your pull requests with a failed pipeline
- Review requests
- Your own open pull and merge requests (drafts are left out)
- New assignments: GitHub and GitLab issues newly assigned to you
- Comments and mentions: new comments on your GitHub and Linear tasks
- Notifications that do not belong to a task you already see
- Tasks your Grok Bot added (see [Grok Bot connector](#grok-bot-connector))
- Unread Slack messages and mentions

When you first connect a service, its existing issues are not shown as new. Only later assignments are.

Keys in the list:

- J and K move down and up
- ↵ does the main thing for that row (Jump, Start or Open), and ⌘↵ shows it in its own section
- E marks it done, H snoozes it for one hour
- S opens Start task, T starts or stops the TMetric timer
- / jumps to the filter, Esc clears it

The right-click menu has the same actions, plus Snooze until tomorrow, Open in browser and Copy link. Done and snooze are saved only on your Mac. Nothing is changed in GitHub, GitLab, Linear or Slack. A done item comes back if something new happens on it, such as a new comment.

Pinned MCP widgets show at the top of the Inbox, under Pinned.

## Projects, branches and git

In Settings → General, set your projects folder. The default is `~/Projects`. Beth lists every git repository in that folder. A git repository is a project folder that tracks changes with git.

For each project you can see the current branch, whether files have uncommitted changes, and whether your branch is ahead of or behind the remote. You can also see local branches and worktrees. A worktree is a second working copy of the same project, usually on another branch, in its own folder.

The first time you use a repository, Beth asks you to approve it if its own git settings can run a program, for example a filter or a submodule update command. Until you approve it, Beth will not scan its status or run git actions. You can revoke approval later from the project page.

On a project page you can:

- Open a terminal in that folder
- Open Claude in that folder, in Beth's terminal
- Reveal the folder in Finder
- Open it in Cursor, if Cursor is installed
- Copy the folder path

Git actions, once the repository is approved:

- Pull (only a fast-forward, which means git will not rewrite your work)
- Pull with rebase
- Push, or push and set origin as the upstream if none is set
- Stash your uncommitted changes (this sets them aside for later)
- Reset soft or reset hard, after a confirmation. Soft keeps your file changes. Hard throws them away.

You can also use these git actions from the right-click menu on a project in the list.

Beth will not force-push, and it will not push certain branches. By default those protected branches are `main`, `master`, `trunk` and `develop`, plus the remote's default branch. You can edit the list in Settings → General. Open a pull request instead of pushing those branches. Push always sends only the current branch to its upstream branch on the upstream's remote, whatever your git push settings say. A branch with no upstream uses Push to origin.

If a pull or rebase stops because of conflicts, a banner appears on the project. Use Resolve… to open the conflict window, or Abort to give up and go back.

## Conflict resolver

When a merge or rebase has conflicted files, open the resolver from the banner on the project. You see the two sides of each change, and you choose what to keep.

You can:

- Apply every change that does not conflict
- Accept the whole left side or the whole right side of a file
- Move to the next or previous conflict (F7 or ⌘↓, and ⇧F7 or ⌘↑)
- Undo the last choice
- Apply your result when you are done, after a confirmation

There is an optional "AI resolve" button. It is off by default. Turn it on in Settings → Models if you want Claude to suggest resolutions. Beth will always show you what it is about to send and ask before it sends anything.

## Terminal

The terminal is a drawer at the bottom of the main window. It supports tabs.

- Show or hide it with ⌘J, or open a tab with ⌘T or the New terminal button.
- Close the current tab with ⌘W when the terminal is focused. If the terminal is not focused, ⌘W closes the window as usual.
- Drag the top edge of the drawer to resize it.
- From a project, Open terminal here or Open Claude here starts a tab in that folder.
- The menu bar's New terminal button opens the window and a new tab.
- The `beth` command already works in Beth's own terminal tabs. See [The `beth` command](#the-beth-command).

## The `beth` command

`beth` lets you ask Beth things from any terminal. Examples:

- `beth agents` lists your agents, `beth jump <name>` jumps to one
- `beth tasks` lists your tasks, `beth start <ID>` opens Start task for one
- `beth timer`, `beth timer start <ID>` and `beth timer stop` work with TMetric
- `beth slack` lists unread Slack messages
- `beth open <project>` opens a project

Beth has to be running. `beth help` shows every command.

To use it in other terminals, go to Settings → General and click Install `beth` command…. Beth shows what it will do and asks first. It adds a link at `~/.local/bin/beth`. If that folder is not on your PATH, Beth offers to add one line to your shell profile, again after asking.

## Calendar reminders

Beth reads the calendars that already appear in the macOS Calendar app. Turn this on in Settings → Calendar with "Remind me of meetings". macOS will ask for calendar access the first time. The Calendar section and the meetings in the menu bar only appear once reminders are on and access is allowed.

You can choose how many minutes before a meeting you are reminded (1, 2, 5, 10 or 15). You can also mark reminders as time-sensitive, and you can include or exclude individual calendars.

If a meeting has a video link, the reminder has a Join button, and so does the menu bar and the calendar list. You can snooze a reminder for one minute.

To see an Outlook or Google calendar here, add that account in System Settings → Internet Accounts first, so it shows up in the Calendar app.

If access is denied, Settings → Calendar will say so, and it offers a button that opens Privacy & Security settings.

## Tasks

If you add a GitHub, GitLab or Linear token in Settings → Accounts, the Tasks section lists work assigned to you, plus review requests and pull or merge requests. You can search and refresh the list (⌘R). The menu bar shows tasks that need attention, and Beth can notify you when a new task is assigned. That notification is on by default.

Pull requests show whether they are drafts, how many approvals they have and whether their checks pass. "No checks reported" means the repository runs no checks on it.

Switch the list to "Waiting for my merge" to see your GitHub pull requests that are approved and have green checks. The menu bar counts them too. Beth never merges for you.

New comments and mentions show on the task they belong to. With GitHub, Beth reads your GitHub notifications for this. Some GitHub tokens cannot read notifications; then tasks still load, just without comments. Marking a comment as seen stays on your Mac for GitHub. For Linear, it also marks the notification read in Linear.

Open a task for its details, or click Start task. Beth shows you a plan and waits for you to confirm. The plan can:

- Create a branch, or a worktree if you turned that on
- Start a TMetric timer (a running timer is stopped first). The timer note includes the issue link.
- Mark the item as started (a Linear issue moves to a started state; a GitHub or GitLab item can get a label you choose)
- Open Claude in Beth's terminal, or in a herdr tab, in the right folder

In Settings → Accounts, under Start task, you can:

- Create a worktree instead of switching the current branch
- Open Claude in a herdr tab instead of Beth's terminal. If herdr is not available, Beth uses its own terminal.
- Set a label to add on GitHub and GitLab
- Name the Linear state a started issue moves to. Empty means the first started state.
- Map a Linear team key to a repository, so Beth knows which folder to use

GitHub and GitLab can also use a different server if you are not on github.com or gitlab.com. Set the base URL in the same Accounts tab.

## Slack

Add a Slack user token in Settings → Accounts to see unread direct messages and mentions. This is read-only: Beth does not send messages.

Notifications are on by default. Message text in the notification is off by default; you can turn that preview on if you want it. If the token does not include history access, Beth shows only "New message" instead of the preview.

## Quiet hours

In Settings → General, turn on "Quiet hours (no notifications)" and pick a start and end time. The default is 22:00 to 7:00. During quiet hours Beth sends no Slack, task, agent or Grok Bot notifications. Everything still shows up in the Inbox.

A Grok Bot request that needs your approval cannot be shown during quiet hours, so Beth refuses it right away and does nothing.

## Voice

You can talk to Beth. Turn it on in Settings → Voice. It is off by default.

Hold the push-to-talk key (right ⌥ by default, or right ⌘, ⌃ or ⇧), speak, and let go. A small capsule shows what Beth hears. Speech is turned into text on your Mac. Nothing is sent anywhere. You can speak English or German. The first time, Beth may need to install the speech model; macOS downloads it from Apple once.

What happens when you let go:

- If the cursor was in a Beth text field or the terminal when you started, the words are typed there. Beth never presses Return for you.
- Otherwise, with "Run commands" (the default), Beth looks for a clear match in the command palette. Say things like "open inbox", "jump to waiting agent" or "refresh tasks". Anything that changes something, such as Start task, still shows its confirm step. If the match is unclear, the palette opens with your words, so you can pick or ask Claude.
- With "Dictate only", Beth shows the text so you can copy it.

German words work for typing. Commands are matched against English titles, so German commands open the palette instead.

Beth asks for microphone and speech recognition access the first time you use voice. Settings → Voice shows both. The key works in every app only if you allow Beth under System Settings → Privacy & Security → Input Monitoring. Without that, it works only while Beth is in front.

## MCP servers

An MCP server is a small program that lets Beth talk to another tool. TMetric is one example. You can add other servers too.

### Adding servers

Beth may show a banner on first launch if it finds servers already set up in Claude Code, Cursor or Claude Desktop. Click Review and import to choose which ones to add. Beth only reads those files. It does not change them.

You can also add or import servers later in Settings → Accounts, under Custom:

- Discover… scans the same places again, plus MCP servers that come with your Claude Code plugins
- Add a custom MCP server, either a local program or an address on the network
- Add a custom service if you only need to store a token

When you save a server, values that look like secrets (tokens, keys, passwords) go into the Keychain, not into the settings file. Beth will show you the command it is about to run and ask you to confirm the first time.

You can test a server after you add it. A test checks that Beth can connect and list the server's tools.

### The MCP section

The MCP section lists your servers and their tools. Pick a tool, fill in the form, and click Run. Beth asks first before any tool that may change something, and warns you when a value looks like a secret. Results stay in memory only.

After a run you can:

- Send to Claude in terminal. Beth shows the full text, the folder and the model, and asks every time. Claude opens in plan mode, so it cannot change anything without you.
- Pin… a read-only tool as a widget, in the Inbox, the menu bar, or both. It refreshes every 1, 5, 15 or 60 minutes. It can notify you when the result changes; the notification never shows the result itself. Turn these off in Settings → General with "MCP widget changes".

### Logging in to a server

Some servers on the network need you to log in. The server then shows "Needs login" and a Log in button. Click it, and a login page opens in a small browser sheet. When you are done, the tools load. The login is kept in the Keychain and renewed by itself. Use Log out to remove it. If you cancel, nothing changes.

A server with its own fixed access token does not need this. Some servers cannot be logged in to yet; Beth says so.

## Plugins

The Plugins section lists the Claude Code plugins and skills on your Mac, with their commands, skills, agents, hooks and MCP servers. Beth only reads them.

Click Run on a command or skill to start it in a new Claude tab. Beth shows the exact text first. You can also run them from the command palette.

You can enable, disable, update, install and uninstall plugins. Beth runs the `claude plugin` command for this, and shows you the exact command and asks first. Only install plugins you trust: they can run code on your Mac.

## Insights

Insights suggests small changes that could save you time. It looks at your skills, your Claude Code sessions, your git history and your installed apps. Then it lists ideas such as "Create a skill", "Adjust a skill", "Remove a skill", "Install an app", "Automate a step" and "Fix a recurring failure". Beth only suggests. It never changes anything by itself.

It is off by default. Turn it on in Settings → Insights with "Productivity insights". The Insights section then shows in the sidebar (⌘0). Turn it off the same way. Beth asks "Turn off and delete insight data?" first. If you agree, it stops any scan and deletes all stored insights. If you cancel, it stays on.

What Beth reads:
- Skills: the Claude Code skills folder in each Claude config folder, and skills inside your chosen folders.
- Claude Code sessions: the session logs in each Claude config folder, from the last 30 days.
- Git history: the last 30 days of commits (no merge commits) in the git repositories under your chosen folders.
- Installed apps: the app names in `/Applications` and `~/Applications`, and the Homebrew list when `brew` is installed.

Beth finds your Claude config folders by looking for `.claude` and `.claude-*` in your home folder. It reads no other file in your home folder.

You choose the folders in Settings → Insights. Use "Add projects folder" or "Add folder…". The list starts empty, and Beth reads nothing outside the folders you add. You can turn off each of the four sources on its own.

What Beth never reads:
- Files and folders named `.env` or `.env.*`, `.netrc`, `.npmrc`, `.pypirc`, `kubeconfig`, `.ssh`, `.aws`, `.gnupg`, `.kube`, and `gh` inside `.config`
- Files ending in `.pem`, `.key`, `.p12` or `.keystore`
- Names that start with `id_`, `credentials` or `service-account` (for `.json` files), and names with "token" or "secret" in them
- The inside of `.git` folders. Git history comes only from `git log`.
- Links to any of these places. If a link points into one, Beth skips it.

Beth does not open these, and does not check their size. It only counts them. The header shows "Skipped N protected files". Git repositories that Beth may not run git in yet are skipped too. The header shows "Skipped N repositories that need approval". Approve them in Projects, then scan again.

Everything stays on your Mac. Nothing is uploaded. Beth keeps counts, short labels and file paths, with anything that looks like a secret replaced by `[hidden]`. It does not keep the text of your prompts or answers. The only thing that leaves Beth is what you send with Send to Claude, after you confirm it.

The Insights list:
- The header shows "Last scan …" (or "Not scanned yet") and a Scan now button.
- With no folders chosen, you see "No folders chosen yet" and an Open Insights settings button. When a scan finds nothing, you see "Nothing to suggest yet".
- Each row shows a title and a badge for the kind. Below it: "Seen N times in D days", the estimate, up to 3 examples, and "Relates to: …" when another suggestion is linked.
- The biggest estimate comes first.
- Send to Claude shows the whole prompt, the folder and the model each time, and asks "Send this suggestion to Claude?". On Send, Claude opens in plan mode in a new terminal tab. The button is off when the prompt looks like it holds a secret.
- Done means you made the change. Dismiss hides the suggestion. A dismissed suggestion stays hidden after the next scan.

Estimates are estimates. Beth counts how often something happened, then multiplies by a fixed guess of minutes for that kind of suggestion. It shows "~N min/week, estimate". Some suggestions, such as removing a skill or merging overlapping skills, have no estimate. Beth shows no scores and no percentages.

After you click Done, Beth checks again. The row shows "Checking again on <date>", 7 days later. On the first scan after that date, it counts the same thing over the 7 days since you clicked Done. You then see "Before 9/week, after 1/week", or "No change, consider adjusting." when it did not go down.

Schedule: choose "Manual only" (the default), "Daily" or "Weekly" in Settings → Insights. While Beth is running, it checks every hour whether a scan is due. You can always use Scan now. Beth sends no notifications for Insights.

## TMetric timer

TMetric is not connected with a token typed into Beth. It goes through a local MCP server.

In Settings → Accounts → TMetric, pick an MCP server, or import one from Claude Code, or add one by hand. The usual setup is a `node` command that runs the TMetric server, with your TMetric API token stored as a secret. After you choose a server, use Test. If Beth asks you to confirm the command, review it, then click Run and test.

Once it is connected, the menu bar and the Time section show the running timer. You can stop it (Beth asks you to confirm) or start one with a short note about what you are working on.

## Grok Bot connector

Beth can let your Grok Bot (or another remote MCP client) read a short summary of your day. It is off by default. Set it up in Settings → Grok Bot.

- Beth only listens on your own Mac. To reach it from the internet, run your own tunnel and paste its public `https` address into Settings. Beth then shows the address to give the bot.
- The bot needs the access token shown in Settings. Rotate… makes a new one; the bot then needs the new token too.
- Pick which tools the bot may use. "Get agent status" and "List today" only read. Choose "Counts only" or "With titles" for how much they share. Anything the bot reads may be kept in its chat history.
- "Add task" lets the bot add a task to a list in Beth. It is off by default. Every time the bot uses it, Beth shows a notification with the task, and you click Approve or Reject. No answer within 2 minutes counts as no. If Beth cannot show the notification (notifications not allowed, or quiet hours), the request is refused right away. Added tasks appear in the Inbox under Tasks. Press E to remove one when it is done.
- The call log lists which tools were called and how it went, never what was sent.

Turning the connector on asks for notification permission, and Settings shows a red notice when notifications are not allowed.

## Settings, accounts and secrets

Settings is a section in the main window. Open it from the sidebar, the menu bar panel, the window toolbar, or with ⌘,.

- General: launch at login, Dock icon, global hotkey, projects folder, protected branches, notification switches, quiet hours, the `beth` command, and Uninstall.
- Accounts: GitHub, GitLab, Linear, Slack and TMetric, plus custom servers and Start task options.
- Agents: Claude Code hooks and the agent notification switch.
- Models: which Claude model Beth uses for things like "Open Claude here", and the switch for AI resolve in the conflict resolver.
- Calendar: reminders, lead time and which calendars to include.
- Voice: voice input, push-to-talk key, language and permissions.
- Grok Bot: the connector, its token, tools and call log.
- Insights: the on/off switch, sources, schedule and folders.

Tokens and other secrets live in the macOS Keychain, the password store on your Mac. In Keychain Access, look for the service name `io.github.hcuffy.beth`. Account names for the built-in services look like `integration.github`. Custom server secrets and MCP logins are stored there too.

Beth does not put tokens in ordinary settings files, in logs, or in the project folder. The list of custom servers (without the secret values), Inbox done and snooze marks, pinned widgets, Grok Bot tasks, the Grok Bot call log and your insights (`insights.json`) are saved under `~/Library/Application Support/Beth/`.

To remove a token, use the Remove button in Settings → Accounts, or delete the item in Keychain Access.

## Uninstall

Settings → General → Uninstall… removes Beth from this Mac.

1. If a Claude session is still running, Beth asks "A Claude session is still running. Continue?" first. No stops here.
2. One window asks "Are you sure?" and lists what Beth found, each with a checkbox. All are checked. Uncheck what you want to keep.
   - Beth's hooks in Claude Code settings. Only Beth's entries go. Your other settings and hooks stay, and a `.beth-backup-` copy is saved first.
   - Launch at login.
   - The `beth` command link in `~/.local/bin`, if it points into Beth.app.
   - The local "Beth Dev" signing certificate and its private key.
   - Privacy permissions for calendar, microphone and speech recognition.
   - Beth's data folder `~/Library/Application Support/Beth/`, with conflict backups.
   - Caches, web storage and saved window state that macOS keeps for Beth.
   - All of Beth's settings.
3. Click Uninstall. Beth removes the checked items, moves itself to the Trash and quits. There is no undo.

Beth always keeps: your tokens and other Keychain items, every `.beth-backup-` copy, and your shell profile. If you added Beth's folder to `PATH` in `~/.zprofile`, remove that line yourself. If something cannot be removed, Beth shows what failed before it quits.

## Troubleshooting

**Beth freezes or does not react to clicks.** Force quit it in Activity Monitor, then open it again. Beth asks whether to reset its settings, because it did not close properly. Choose the red Reset settings button, or Keep settings to change nothing. The same question appears after a crash or a power cut. You can also hold ⌥ Option while you open Beth to reset without the question, and keep holding it until the menu bar icon appears. You can also run `open /Applications/Beth.app --args --reset-settings` (use `~/Applications` if you installed with `make install`). Beth saves a copy of your settings in `~/Library/Application Support/Beth/settings-backups`, then starts with the default settings. If the copy cannot be saved, nothing is reset. Your tokens, accounts and local tasks stay. You need to set your choices again, such as the projects folder, protected branches and approved repositories.

**I do not see Beth in the menu bar.** Check that `~/Applications/Beth.app` is running. Open it from there if needed. If you just rebuilt the app, `make install` quits the old one and opens the new one.

**macOS keeps asking for calendar or Keychain permission after every rebuild.** Run `sh scripts/createDevSigningIdentity.sh` once, then `make install` again, and grant the permission one more time. After that it should stick.

**Notifications never appear.** In Settings → General, click Allow notifications. If macOS still blocks them, open System Settings → Notifications and allow Beth. Also check that quiet hours are not on.

**A section is missing from the sidebar.** Sections only appear once their service is set up. Add the token in Settings → Accounts, turn on meeting reminders and allow calendar access, or turn on an MCP server.

**Insights says it skipped repositories.** Those repositories need approval before Beth runs git in them. Open the project in Projects and approve it, then use Scan now.

**Insights shows nothing.** Add a folder in Settings → Insights, and check that the sources you want are on. Insights also needs enough history before it suggests anything.

**Calendar access is denied.** In Settings → Calendar, use Open Privacy & Security settings, and allow Beth to access your calendars.

**A project says I must approve it, or git buttons are disabled.** Open the project and approve it. Beth will not run git commands in a folder until you do.

**I cannot push my branch.** If the branch is protected (`main`, `master`, `trunk`, `develop`, or another name you added), Beth refuses the push. Open a pull request instead. If git itself reports an authentication error, that is your GitHub or GitLab login, not Beth.

**A pull or rebase is stuck.** Open the project. Use Resolve… if there are conflicted files, or Abort to return to the previous state.

**Agent status looks late or wrong.** Install Beth's hooks in Settings → Agents for each Claude config folder. Also check that notifications are allowed if you expected an alert.

**TMetric says it is not connected, or asks for confirmation.** Open Settings → Accounts → TMetric. Confirm the command if Beth shows it, then Test. Check that the server path is correct and that the token is saved as a secret.

**Tasks or Slack are empty.** Add the matching token in Settings → Accounts. For GitHub or GitLab on your own server, also set the base URL. For Linear issues, map the team key to a repository if Start task cannot suggest a folder.

**GitHub comments do not show on tasks.** Some GitHub tokens cannot read notifications. Use a token that can, or check the task in GitHub.

**A remote MCP server stops answering.** After the time limit, Beth closes the connection and reconnects on the next call. The connection is closed only once, and Beth no longer quits when this happens.

**An MCP server says it needs a login.** Open the MCP section and click Log in. If the login keeps failing, log out and try again. Beth stops a login when the login server sends back more than 64 KB. It then says the answer was too large.

**The push-to-talk key does nothing in other apps.** Allow Beth under System Settings → Privacy & Security → Input Monitoring, or bring Beth to the front first.

**`beth` says Beth is not running.** Open Beth first. If the command is not found, use Install `beth` command… in Settings → General.

**A token I saved is missing after a rebuild.** See the signing note above. You can also look in Keychain Access under `io.github.hcuffy.beth`.

## Coming later

These are planned, but not built yet. Details live in [`docs/PLAN.md`](PLAN.md).

- Voice replies to agents, and voice commands for the timer
- More tools for the Grok Bot connector
- A list of Linear issues that are ready for you
- A signed download or Homebrew install, so you do not have to build from source
