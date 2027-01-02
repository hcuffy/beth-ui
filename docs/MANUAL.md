# Beth manual

Beth is a small app for your Mac. It lives in the menu bar, and it can also open a full window. The idea is simple: keep your coding day in one place, instead of jumping between lots of apps.

This manual describes what you can do today. Near the end is a short list of things that are still being built. The full plan is in [`docs/PLAN.md`](PLAN.md).

If you change something a person can see in the app, update this page in the same change, using the same plain language.

## Install and first run

Beth needs macOS 26 or newer. It is not in the App Store yet.

### Download

1. Download `Beth-<version>.dmg` from the GitHub Releases page of the project.
2. Open the disk image and drag Beth to Applications.
3. Open Beth. The disk image is not signed by Apple yet, so macOS may warn the first time. The README explains how to open it anyway.

A Beth icon appears in the menu bar, near the clock.

Beth can update itself after that. See [Updates](#updates).

### First run checklist

1. Open Beth from the menu bar icon. The window opens on the Inbox.
2. In Settings → Accounts, add the tokens for the services you use (GitHub, GitLab, Linear, Slack). Each section appears once its service is set up.
3. In Settings → Agents, install Beth's hooks for the most accurate agent status. Beth shows the change first.
4. In Settings → Workspace, check your projects folder, then approve a repository the first time you use git in it.
5. In Settings → Notifications, allow notifications. Optional: Settings → Calendar for meeting reminders, and Settings → General to launch at login or add the `beth` command.

### Build from source

You need Apple's command line tools for Xcode 26. In Terminal, run `xcode-select --install` if they are not already installed. Then, in the Beth folder, run:

```sh
make install
```

That builds the app, copies it to `~/Applications/Beth.app`, and opens it. To make a disk image for someone else, run `make dmg`. It builds the image in the `dist` folder. The README has the steps for people who work on the code.

### Quit and remove

To quit, use Quit in the menu bar panel, or the Beth app menu, or press ⌘Q. Quitting takes a few seconds at most. An MCP server that does not stop in time is force-stopped.

To remove Beth, use Settings → General → Uninstall…, or quit it and delete `Beth.app`. Your tokens stay in Keychain Access, in the single `beth.vault` item, until you delete it. See [Settings, accounts and secrets](#settings-accounts-and-secrets).

## The menu bar and the window

On a small screen, the menu bar panel scrolls its sections and keeps its buttons in view.

Click the Beth icon in the menu bar to open a compact panel. Agents always come first. Below them, the panel shows only what you have connected:

- How many Claude Code sessions are working or waiting, and the ones waiting for you
- A line with how many unseen Inbox items need you
- Tasks that need attention, and pull requests waiting for your merge
- Your next meeting, with a Join button when Beth finds a meeting link, and today's remaining meetings
- Your TMetric timer, with Start and Stop
- Unread Slack messages
- The Focus auto-reply switch, with its status (when Slack is set up)
- The Vacation Mode switch, with its status. While it is on, the switch is orange with an umbrella, so you always see it (when Slack is set up)
- Pinned MCP widgets

A number next to the menu bar icon shows how many Inbox items you have not seen yet. It goes down when you open an item or mark it done. It is hidden when there are none, and shows "99+" above 99.

From the panel you can use Open Beth, Commands (the command palette), Terminal (a new terminal tab), Settings and Quit. These are text buttons in rows of three at the bottom of the panel. A Voice button and a Voice Control button join them when voice input is on. The last row fills the full width. Click a waiting session to jump to it.

Open Beth to get the full window. Beth opens on the Inbox. The sidebar only shows a section once its service is set up. The sidebar lists the sections in the same order as their shortcuts, ⌘1 down to ⌘0. Agents, Inbox, Projects, Plugins and Settings are always there.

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

The shortcuts stay the same even when a section is hidden. If a section disappears while you are looking at it, Beth goes back to the Inbox.

Most sections show a list, then the details of the selected item. Time and Insights use the whole area next to the sidebar instead, because they have no items to select.

The window toolbar has the command palette (⌘K), Show or Hide terminal (⌘J), New terminal (⌘T), and Settings (⌘,). To quit, use ⌘Q, the Beth app menu, or Quit in the menu bar panel.

Notices at the top of the window, such as adding the `beth` command or importing MCP servers Beth found, show the message on the left and the buttons on the right. The main action comes first. Every notice has a Not now or Dismiss button to hide it. Long text wraps to a second line.

By default Beth stays in the menu bar and does not show a Dock icon. Turn on "Show Dock icon" in Settings → General if you want one. You can also turn on "Launch at login" so Beth starts when you log in.

Rest the pointer on a button to see a short tooltip. Turn tooltips off in Settings → General, under Appearance and help.

The filter or search text in Inbox, Tasks, MCP and Plugins stays when you switch to another section. Clear it to see everything again. A kept filter can hide the row that "Show in section" points to; its details still open.

### Silencing sections

Right-click Inbox, Agents, Tasks, Slack, Calendar or MCP in the sidebar, or use Settings → Notifications → Silence.

- **On:** notifications and counts.
- **Silent:** no notifications. Counts stay.
- **Dead silent:** no notifications, no count in the menu bar or sidebar, and the section leaves the menu bar popup. It still works in the main window.

"Dead silent everywhere" sets every section at once. Requests from the remote connector to approve a change always notify, because an unanswered request is rejected.

## Global hotkey

You can show or hide Beth from any app with one key combination. It is off by default. Turn it on in Settings → General, under Global hotkey.

Pick your own shortcut. Click "Record shortcut", then press the keys you want. Use at least one of ⌘, ⌥ or ⌃ with a key. Shift alone is not enough. Press Esc to cancel. "Presets" offers ⌥ Space and ⇧⌘ Space. "Clear" removes the shortcut.

The hotkey brings the main window to the front. If the main window is already in front, it hides Beth. If macOS or another app already uses your shortcut, Beth says so and keeps the shortcut that worked before.

## Command palette

Press ⌘K, or use the palette button in the toolbar or the menu bar panel. Type a few letters to find:

- A section to go to, including Settings
- Actions, such as a new terminal tab, show or hide the terminal, refresh tasks, voice input, Toggle Focus auto-reply, Mute or Unmute notifications, or Scan Insights
- A live agent to jump to, or "Jump to waiting agent", which picks the one that needs you most
- A task to start or open
- A project to open a terminal or Claude in
- An MCP tool to run, or a pinned widget to refresh
- A plugin command or skill to run

Use ↑ and ↓ (or ⌃N and ⌃P) to move, ↵ to run, and Esc, the close button or a click outside to close it. Each row shows its shortcut.

If nothing fits, the last row is "Ask Claude" with what you typed. Beth first shows the question, the folder and the model, and waits for a second ↵. Then it opens Claude with that question in a new terminal tab.

## Claude Code sessions

Beth looks for Claude Code sessions across your usual config folders. That includes the default `~/.claude` folder and any extra folders named like `~/.claude-something`. Beth also reads the folder you set with `CLAUDE_CONFIG_DIR`, and the folder used by a running Claude session. Folder names with spaces work. Beth only reads these folders. Writes still stay inside your home folder and still ask first.

Each session has a status:

- Working: Claude is busy.
- Waiting for your reply: Claude has stopped and needs you.
- Needs permission: Claude is waiting for you to allow something.
- Done, not yet seen: the session finished and you have not opened it yet.
- Idle: nothing is happening.
- Not running: the session is in the history, but it is not open right now.

When nothing needs you, the menu bar icon is a plain outline that follows the color of your menu bar. When a session needs you, it turns colored and its center changes shape, so color is never the only cue: a check mark for done, a diamond for waiting for your reply, and a triangle with an exclamation mark for needs permission. The Agents list shows a badge for those. Open a session to see its folder, branch, config folder, and the last message from Claude. Open "Conversation" on the same page to read what you and Claude said.

Search finds a session by what was said in it, not only by its title. Type words in the Agents search field. Beth looks in the title, folder, branch and config folder, and in your prompts and Claude's replies from the last 30 days. Every word must appear. Case and accents do not matter, so `muller` finds "Müller". Each result shows a short piece of the text with your words highlighted, and says if it matched the title or the conversation. Open a result to see the conversation scrolled to that message. Beth does not search tool output, such as file contents or command results. The first search after you start Beth takes a moment while it reads the conversations. Beth keeps this in memory only and writes none of it to disk. The list shows the first 100 matches and tells you when there are more. Beth stops reading once it has 200 matches, keeps only a limited amount of conversation text in memory, and forgets it all when you clear the search field.

From a session you can:

- Jump to pane. It shows only when the session runs in a herdr pane, herdr is on, and a terminal app is available. Herdr is a tool that keeps several agent terminals in one window. Beth uses it when it is installed. When a herdr folder has more than one agent, open session or running Claude process, Beth cannot tell which pane is which. It then turns Jump to pane and replies off for those sessions and says so on the session page.
- Resume in Beth, which reopens the session in Beth's own terminal. A damaged transcript shows as "(unreadable transcript)" and cannot be resumed or forked.
- Fork in Beth, which starts a copy of the session so you can try a different path.
- Stop session, which shows only while the session is running. It also sits in the right-click menu of a running session in the list. Beth asks first and names the session and its folder. Cancel does nothing. If you confirm, Beth asks Claude to exit. If Claude is still running after a few seconds, Beth ends it. The conversation stays and you can resume it later. In Beth's own terminal the tab stays open as a normal shell. Stop is greyed out, with a reason, when Beth cannot tell which process belongs to the session, for example when two Claude sessions run in the same folder. Beth stops the Claude process only. It does not close the terminal window or herdr pane.

Beth can also notify you when an agent needs you. This is on by default. You can turn it off in Settings → Agents.

For the most accurate status, install Beth's hooks in Settings → Agents. A hook is a small helper that Claude Code runs when something happens, so Beth hears about it right away. Beth shows you the exact change, makes a backup first, and waits for you to confirm. Without hooks, Beth still tries to guess the status from herdr and from which processes are running, but that can lag.

Beth asks macOS for permission to notify you the first time it has a notification to show. In Settings → Notifications, a notice stays visible while macOS has not been asked yet or is blocking Beth. Click Allow notifications to ask, or Open Notifications settings to turn them on in System Settings. You can send a test notification from the same place.

Settings → Agents has four groups:

- **Monitoring:** "Watch for running Claude Code sessions" is on by default. Turn it off and Beth stops looking at running processes and stops asking herdr. Hooks still report status, and nothing is deleted. The Agents list then shows a short note with a "Turn on" button. "Use herdr when installed" is on by default only if herdr is found. If herdr is not installed, the switch is off and greyed out. Install herdr and restart Beth to use it.
- **Apps:** "Terminal app" is the app Beth brings forward when you jump to an agent's pane. Automatic uses the first installed one of Ghostty, iTerm, Terminal, Warp, WezTerm, kitty and Alacritty. Pick another one from the list, or use "Choose app…" for any app. "Open in…" is the editor for the project action. Automatic uses the first installed editor from a list that includes Visual Studio Code, Cursor, Zed, Xcode, Sublime Text, Windsurf, the JetBrains IDEs and Android Studio. Use "Choose app…" for any app.
- **Claude Code hooks:** install or remove Beth's hooks for each Claude config folder found. Beth shows the change and asks first.
- **Notifications:** the switch for agent notifications.

## Inbox

If the pinned widgets file is damaged, the Inbox says so. Beth leaves the file as it is. In Settings → Diagnostics, a feature that is switched off says "Off", and one without its account says "Not set up".

The Inbox gathers everything that needs you, most urgent first:

- Agents that need permission or wait for your reply
- Your pull requests with a failed pipeline
- Review requests
- Your own open pull and merge requests (drafts are left out)
- New assignments: GitHub and GitLab issues newly assigned to you
- Comments and mentions: new comments on your GitHub and Linear tasks
- Notifications that do not belong to a task you already see
- Tasks your remote connector added (see [Remote connector](#remote-connector))
- Unread Slack messages and mentions

When you first connect a service, its existing issues are not shown as new. Only later assignments are.

Keys in the list:

- J and K move down and up
- ↵ does the main thing for that row (Jump, Start or Open), and ⌘↵ shows it in its own section
- E marks it done, H snoozes it for one hour
- S opens Start task, T starts or stops the TMetric timer. Beth asks first before it stops a running timer, and names the task that is running.
- / jumps to the filter, Esc clears it

On a "Waiting for your reply" row, only ↵, ⌘↵ and E work. S, T and H do nothing there. E dismisses it (see [Focus auto-reply](#focus-auto-reply)). The shortcut bar at the bottom shows only the keys that work for the selected row.

When the Inbox is empty, it says "All clear" only if at least one service is connected and loaded. With nothing connected it says "Nothing connected yet" and offers a button to Settings → Accounts. If a service fails to load, the Inbox shows a line such as "2 sources failed to load" with a "Check accounts" button, so an empty list is not mistaken for a clear one.

The right-click menu has the same actions, plus Snooze until tomorrow, Open in browser and Copy link. Done and snooze are saved only on your Mac. A done item comes back if something new happens on it, such as a new comment.

After Done or Snooze, a small "Done · Undo" or "Snoozed · Undo" bar shows at the bottom of the Inbox. Click Undo or press ⌘Z to take back that one step. The × hides the bar; ⌘Z still works. Only the last step is kept. A later voice "add task", terminal show or hide, or notification mute replaces it. Dismissing a "waiting for your reply" item cannot be undone and also clears it. While the terminal has the keyboard, ⌘Z does not undo an Inbox step.

Seen items: when you select an item or press ↵ on it, Beth counts it as seen. The numbers in the menu bar and the sidebar go down by one, and the blue dot and the bold time beside the row go away, but the row stays in the list at full strength. Press E to remove it. If something new happens on the item, the dot comes back and it counts again. "Mark all as read" in the toolbar marks every item as seen.

Reading works both ways. Opening an item in Beth (↵, "Open in browser", "Show in section" or "Mark all as read") marks it read in the service: a GitHub notification thread, the unread notifications of a Linear issue, or a Slack conversation (see [Slack](#slack)). If the service does not allow it, for example with a token that has no notification access, the item is still marked seen on your Mac and Beth shows no error. Nothing else is changed in GitHub, GitLab, Linear or Slack. Reading an item in GitHub, Linear or Slack removes it from the Inbox at the next check. GitHub notifications about an issue or pull request that is closed or merged are not shown. GitLab has no read state, so items there leave only when they are closed or resolved.

When an item is closed, merged or resolved in its service, it leaves the Inbox at the next refresh. If a refresh could not load everything, or GitHub or Linear could not load notifications, Beth keeps what it did not get back for at most one hour, then removes it. Beth checks tasks every 5 minutes and Slack every 2 minutes in the background, also when no window is open, so the number stays current and notifications can arrive.

Pinned MCP widgets show at the top of the Inbox, under Pinned.

## Projects, branches and git

In Settings → Workspace, set your projects folder. The default is `~/Projects`. Beth lists the git repositories it finds in that folder. A git repository is a project folder that tracks changes with git.

By default Beth only looks at the folders directly inside it. If your repositories sit deeper (for example `code/team/repo`), raise "Look this many folders deep" to 2 or 3 in the same place. A folder that is a repository is listed and not searched further. Hidden folders, `node_modules`, `Pods`, `.build`, `build` and `vendor` are skipped. If two repositories have the same name, the folder they sit in is shown under the name. When nothing is found, the Projects list offers "Choose folder…" and "Look deeper" (one level more, up to 3).

Some projects you may not care about. Rest the pointer on a project, or tab to it, and click the crossed-out eye, or right-click it and choose Ignore project. The project moves to "Ignored" at the bottom of the list, and the number next to Projects in the sidebar no longer counts it. Ignored projects also say "Ignored" in words. Click "Ignored" to open that part, then click the eye to bring a project back. Search also finds ignored projects. Search is the standard field in the window toolbar (⌘F). While Beth rescans, a small spinner shows next to Refresh. If the projects folder is missing, Open Settings opens the Workspace tab. Ignoring changes nothing else: the folder and git stay as they are.

For each project you can see the current branch, whether files have uncommitted changes, and whether your branch is ahead of or behind the remote. You can also see local branches and worktrees. A worktree is a second working copy of the same project, usually on another branch, in its own folder.

The first time you use a repository, Beth asks you to approve it if something in it can run a program or change where git sends data. That covers:

- its own git settings, for example a filter, an SSH command, any `http` setting such as a proxy or switched-off certificate checks, or a Git LFS transfer program
- executable hooks in its hooks folder (a hooks path that is not a folder, such as `/dev/null`, holds none)
- the same things in a submodule or another repository nested inside it

Click Review… to see each setting and hook before you click Approve. If anything changes while the list is open, nothing is approved and Beth shows the new list. Header values and passwords in web addresses are hidden in the list.

Until you approve it, Beth shows only branch names, without dates, and will not scan its status or run git actions. Beth never downloads missing files of a repository by itself. You can revoke approval later from the project page. Beth checks all of this again before every git action, and refuses if it changed and you have not approved it. The push sheet, the reset box and the conflict window check it too.

If Beth cannot read a hooks folder or a hook, or repositories are nested more than 8 levels deep, the project shows an error and Beth runs no git actions there. Beth also refuses to apply a stash or start a branch that would bring in a nested repository with settings that can run a program. Before a pull, stash apply or new branch it also looks for repositories inside repositories that git does not track, and for settings that only a linked worktree loads.

On a project page you can (the buttons move to a second line when the window is narrow):

- Open a terminal in that folder
- Open Claude in that folder, in Beth's terminal
- Reveal the folder in Finder
- Open it in your editor. The button reads "Open in <editor name>" and is hidden when Beth finds no editor. Choose the editor in Settings → Workspace, under Editor.
- Copy the folder path

Git actions, once the repository is approved:

- Pull (only a fast-forward, which means git will not rewrite your work)
- Pull with rebase
- Push, or push and set the upstream if none is set
- Stash your uncommitted changes (this sets them aside for later)
- Reset soft or reset hard, after a confirmation. Soft keeps your file changes. Hard throws them away. The box names the project and branch. If the branch, the last commit, the list of changed files or their content changes while it is open, Beth resets nothing.

Before a pull, a stash apply or pop, starting a branch, Continue or Abort, Beth also checks every other repository inside the project folder, including ignored and untracked ones. If one has settings or hooks that can run a program, Beth does nothing and names it. Approving the project does not cover it: remove it, or run the action in a terminal if you trust it. In a very large folder with many untracked files this check can fail, and then Beth does nothing.

While a merge, rebase, cherry-pick or revert is in progress, Pull, Pull with rebase, Stash and applying or popping a stash are off. When a git action fails, Beth says in plain words what went wrong and shows git's own output below. If the network drops, check the project: if a rebase stopped halfway, its banner offers Continue and Abort.

Pull never sets uncommitted changes aside by itself, even if your git settings ask for it (`autoStash`). A pull that would overwrite your changes stops, and Pull with rebase stops whenever you have uncommitted changes. Commit or stash them first.

You can also use these git actions from the right-click menu on a project in the list.

Beth will not force-push, and it will not push certain branches. By default those protected branches are `main`, `master`, `trunk` and `develop`, plus the remote's default branch. You can edit the list in Settings → Workspace. Open a pull request instead of pushing those branches. Push always sends only the current branch to its upstream branch on the upstream's remote, whatever your git push settings say. A branch with no upstream uses Push to origin: it pushes to the remote of the branch's upstream, or the only remote, or `origin`. Protected branches stay blocked on every remote. Before pushing, Beth shows the exact target, such as `origin/my-branch`. If the branch, target or the remote's push address changes before you confirm, nothing is pushed.

If a pull or rebase stops because of conflicts, a banner appears on the project. Use Resolve… to open the conflict window, or Abort to give up and go back. Abort works for a merge, rebase, cherry-pick or revert, and asks first: your manual edits and resolved files from it are lost, and this cannot be undone. Return and Esc both choose Cancel.

Before Continue, Beth reads the files git keeps for the unfinished operation. It continues only plain "pick", "drop" and, for cherry-pick and revert, "revert" steps. If there is any other step, such as "exec", "reword", "edit" or "squash", a chosen merge strategy, a revert or cherry-pick of a merge commit, or a file Beth does not know, it does nothing and asks you to finish in a terminal if you trust the repository.

## Conflict resolver

When a merge or rebase has conflicted files, open the resolver from the banner on the project. You see the two sides of each change, and you choose what to keep.

You can:

- Apply every change that does not conflict
- Accept the whole left side or the whole right side of a file
- Move to the next or previous conflict (F7 or ⌘↓, and ⇧F7 or ⌘↑)
- Undo the last choice
- Apply your result when you are done, after a confirmation

Some conflicts only let you pick one side for the whole file:

- Symbolic links.
- Submodules. Beth records the commit you pick and leaves the submodule's folder as it is.
- Files that are not UTF-8 text, binary files and files larger than 2 MB.

If git cannot read a file, Beth shows an error and offers no choices. If the conflict changed outside Beth since the window opened, for example because you aborted the merge in a terminal, Beth changes nothing and loads the conflicts again.

Apply is off while Beth is reading the conflicts. If you abort the merge or rebase, its resolved files leave the list.

Once a file is applied, it is marked resolved. You can still look at it, but you cannot change it in this window. If the same file conflicts again, click Resolve… on the banner to read it fresh.

There is an optional "AI resolve" button. It is off by default. Turn it on in Settings → Models if you want Claude to suggest resolutions. Beth will always show you what it is about to send and ask before it sends anything.

## Terminal

The terminal is a drawer at the bottom of the main window. It supports tabs.

- Show or hide it with ⌘J, or open a tab with ⌘T or the New terminal button.
- Switch tabs by clicking them or with ⌘⇧] (next) and ⌘⇧[ (previous). Tabs are buttons, so VoiceOver and the keyboard can use them.
- Close the current tab with ⌘W when the terminal is focused. If the terminal is not focused, ⌘W closes the window as usual.
- If a program is still running in the foreground in a tab, closing the tab or quitting Beth asks first. Quitting asks once for all such tabs. Update and Restart and Reset settings ask in the same way. A job you started with `&` does not count.
- The drawer is closed when Beth starts. Hover a tab to see its full title and folder.
- "Close terminal tab" shows in the command palette only while a tab is open.
- Help → Beth Help opens this manual.
- Drag the top edge of the drawer to resize it.
- In Settings → Workspace, under Terminal, "Terminal appearance" is Follow system, Dark or Light. Follow system uses a light terminal in light mode and a dark one in dark mode. "Terminal font size" is 9 to 24 pt, default 12. Open terminals change at once. Your running commands and scrollback are not touched.
- From a project, Open terminal here or Open Claude here starts a tab in that folder.
- The menu bar's New terminal button opens the window and a new tab.
- The `beth` command already works in Beth's own terminal tabs. See [The `beth` command](#the-beth-command).

## The `beth` command

`beth` lets you ask Beth things from any terminal. Examples:

- `beth agents` lists your agents, `beth jump <name>` jumps to one
- `beth tasks` lists your tasks, `beth start <ID>` opens Start task for one. If a task source cannot be reached, it still lists the tasks it has, prints the error and exits with code 1.
- `beth timer`, `beth timer start <ID>` and `beth timer stop` work with TMetric
- `beth slack` lists unread Slack messages
- `beth open <project>` opens a project

Beth has to be running. `beth help` shows every command.

The first time you open the main window, a notice at the top asks "Add the `beth` command to your terminal?". Click Install and Beth shows what it will do and asks first. Click Not now to skip. Beth does not ask again. You can install it any time in Settings → General, under Command line. It adds a link at `~/.local/bin/beth`. If that folder is not on your PATH, Beth offers to add one line to your shell profile, again after asking.

## Calendar reminders

Beth reads the calendars that already appear in the macOS Calendar app. Turn this on in Settings → Calendar with "Remind me of meetings". macOS will ask for calendar access the first time. The Calendar section and the meetings in the menu bar only appear once reminders are on and access is allowed.

You can choose how many minutes before a meeting you are reminded (1, 2, 5, 10 or 15). You can also mark reminders as time-sensitive, and you can include or exclude individual calendars.

Click a reminder to open that meeting in Beth's Calendar section. If a meeting has a video link, the reminder has a Join button, and so does the menu bar and the calendar list. You can snooze a reminder for one minute.

To see an Outlook or Google calendar here, add that account in System Settings → Internet Accounts first, so it shows up in the Calendar app.

If access is denied, Settings → Calendar will say so, and it offers a button that opens Privacy & Security settings.

## Tasks

If you add a GitHub, GitLab or Linear token in Settings → Accounts, the Tasks section lists work assigned to you, plus review requests and pull or merge requests. Beth reads up to 10 pages of 50 per list from each source. When a source has more tasks than that, the list shows "Showing the first N tasks from <source>." above it. If a source fails part way, the tasks already loaded stay in the list and the source shows its error line. You can search and refresh the list (⌘R). The menu bar shows tasks that need attention, and Beth can notify you when a new task is assigned. That notification is on by default.

**Sort** (arrows button): by last modified, created, assigned, priority label, project or connection. "Reverse order" flips it. Sorting by project or connection also groups the list that way. "Assigned" is the date Beth first saw the task in your list, so tasks that were already there on the first load share one date.

**Filter** (lines button): by connection, project or label. "Clear filters" shows everything again.

**Labels** show as colored chips, with the labels from GitHub, GitLab and Linear. Linear priority counts as a label too. Settings → Tasks holds your main labels: Blocker, Critical, High, Medium, Low, Done and Closed. You can add and remove labels, change colors and order, and list other names that mean the same, for example `p1` for High. The top label sorts first. "Restore default labels" asks before it replaces your list.

**Label alerts:** turn on Alert for a label in Settings → Tasks. Beth then notifies you when a task gets that label while Beth is running. Quiet hours apply. Beth only loads open tasks, so a task you close leaves the list without a Done or Closed alert.

Pull requests show whether they are drafts, how many approvals they have and whether their checks pass. "No checks reported" means the repository runs no checks on it.

Switch the list to "Waiting for my merge" to see your GitHub pull requests that are approved and have green checks. The menu bar counts them too. Beth never merges for you.

New comments and mentions show on the task they belong to. With GitHub, Beth reads your GitHub notifications for this. GitHub notifications need a classic token with the `notifications` scope. With a fine-grained token, tasks still load, just without comments. Marking a comment as seen stays on your Mac for GitHub. For Linear, it also marks the notification read in Linear. Beth reads the 50 newest GitHub notifications that involve you (mentions, assignments, review requests, your own threads) and, separately, the 50 newest of all your notifications, so many notifications from watched repositories cannot hide a mention. For Linear, Beth reads up to 300 of your newest notifications.

**Change a task:** open it to work on it without leaving Beth.

- **Details:** click Edit to change the description. Beth asks before it replaces the text, and refuses to save if someone else changed it meanwhile.
- **Change status:** GitHub and GitLab items can be closed or reopened. Linear issues can move to any state of their team. Beth asks first. A closed or finished task leaves your list.
- **Comments:** read the first 100 comments and post a new one.

Changes need a token that is allowed to write: Issues read and write on GitHub, the `api` scope on GitLab, and a Linear key that may write. With a read-only token, Beth shows a permission error and changes nothing. Settings → Accounts lists the scopes for each service.

**Ask Claude** is off until you turn on "Ask Claude tab on tasks" in Settings → Models, under AI features. It adds a tab where you can ask about a task or have a comment drafted. Before each question Beth shows exactly what is sent (title, status, labels, description, recent comments and your chat) and waits for Send. Claude cannot change anything. "Use as comment draft" only fills the comment box.

Open a task for its details, or click Start task. Beth shows you a plan and waits for you to confirm. The plan can:

- Create a branch, or a worktree if you turned that on. Beth finds the remote for you: the only remote, else the upstream remote of the current branch, else `origin`. The base branch comes from the remote's HEAD, then `main`, then `master`.
- Start a timer (a running timer is stopped first). The timer note includes the issue link. This step only appears when a time tracker is linked in Settings → Accounts. Without one, the plan has no timer step.
- Mark the item as started (a Linear issue moves to a started state; a GitHub or GitLab item can get a label you choose)
- Open Claude in Beth's terminal, or in a herdr tab, in the right folder

In Settings → Tasks, under Start task, you can:

- Create a worktree instead of switching the current branch
- Open Claude in a herdr tab instead of Beth's terminal. If herdr is not available, Beth uses its own terminal.
- Set a label to add on GitHub and GitLab
- Name the Linear state a started issue moves to. Empty means the first started state.
- Map a Linear team key to a repository, so Beth knows which folder to use
- Set a branch name template. The default is `{type}/{id}-{slug}`: `{type}` is feature or fix, `{id}` is the issue number, and `{slug}` is the title in lowercase words. Titles in any language keep their letters. The field shows a live example and a red message when the template is not valid. An invalid template is ignored and the default is used.

The window also checks the repository's git settings as they are now, and keeps Start off if they need your approval. If the repository has no remote, several remotes with none fitting, or an unknown default branch, the Start task window says what is wrong and how to fix it. The Start button stays off only while "Create branch" is on, so a repository without a remote can still just open Claude. Beth does not guess.

GitHub and GitLab can also use a different server if you are not on github.com or gitlab.com. Set the base URL in Settings → Accounts. The address must start with `https://` and must not contain a user name or password. Beth does not save any other address and tells you why. The menu bar panel says "No tasks" when there are none, and shows the error when tasks cannot load.

## Slack

Add a Slack user token in Settings → Accounts to see unread direct messages and mentions. Each check looks at your 30 most recently active direct messages and your 10 most recently active group messages. Group messages need the `mpim:history` scope to show up as unread. If you have more direct or group messages than Beth reads (600 of each), the Slack list says that some unread messages may be missing. The "Open Settings → Accounts" links in Slack and Tasks open the Accounts tab. Beth sends a message only for Focus auto-reply and Vacation Mode (see below). If Slack cannot load, the Slack list shows one error instead of an empty list.

When you read a message in Slack, it leaves Beth at the next check. When you open a Slack item in the Inbox (↵ or "Mark all as read"), Beth also marks that conversation as read in Slack. This needs the optional token scopes `im:write` and `mpim:write` for direct and group messages, and `channels:write` and `groups:write` for mentions in channels. Without them, Beth only marks the item as seen on your Mac and shows one grey note in Slack saying which scope is missing.

### When automatic replies stop

If Beth cannot read or save `focus-pending.json` or `vacation.json` (damaged, locked, or written by a newer Beth), it sends no automatic replies of that kind and shows why in the menu bar panel and in Settings. Quit Beth, move or repair the file, then open Beth again.

Only one copy of Beth runs at a time. Opening a second copy brings up the first one. After Beth has quit, you can open it again at once.

### Vacation Mode

Turn on "Vacation Mode" in the menu bar panel or in Settings → Notifications, above Focus. The menu bar panel first shows the reply and asks you to press "Turn on". Turning it off is one click. It is off by default and stays on, even after you quit and open Beth again, until you turn it off or your return date starts. While it is on, the menu bar panel shows the switch in orange with an umbrella, and the main window shows a banner with a "Turn off" button.

While Vacation Mode is on, Beth answers new Slack messages for you, sent as you:

- Each new one-to-one message gets your away note in the same chat.
- Each new message that mentions you in a channel or a group message gets your away note as a reply in the thread of that message.

Beth answers each person once, and each thread once. Follow-up messages in the same chat or thread get no second reply. If you turn Vacation Mode off and on again, Beth forgets who it answered, so everyone can get one new reply. Beth only answers messages that arrive after you turned Vacation Mode on, and not when you already answered yourself. For a mention, Beth reads the thread first and stays quiet if you wrote there after the mention. That check needs the scopes `channels:history`, `groups:history` and `mpim:history`; without them Beth cannot see your reply and answers anyway, and it does not retry a reply that may or may not have been sent. With them, Beth tries such a reply at most three times. It does not answer bots, Slackbot, system messages, your own messages, or chats and channels shared with people outside your workspace.

In Settings → Notifications, under Vacation Mode:

- "Away message" is the note. Leave it empty for "I'm currently on vacation and away from Slack." It holds at most 500 characters on one line. "Use the default text" clears it.
- "Say when I am back" adds your return date to the note, for example "I'm currently on vacation and away from Slack. I'll be back on Monday, 5 January 2026." The date follows your Mac's region settings. You can pick tomorrow or any later day.
- The preview shows the exact note, with the date when you turned that on.

With a return date, Vacation Mode turns itself off when that day starts, at midnight on your Mac. Beth saves the day itself, for example 5 January, not a moment in time. If you travel to another time zone, the day stays 5 January, in the reply and for the switch-off, and midnight is the midnight of the time zone your Mac is in. For a return date of Monday, Beth answers until Sunday night and is off on Monday morning, so nobody gets an away note after you are back. Beth checks every minute, and also when it starts, so this also works if Beth was closed on that day. If you turn "Say when I am back" off, Vacation Mode keeps running until you turn it off. You cannot turn Vacation Mode on while the return date is today or earlier.

If Focus auto-reply is on too, Vacation Mode answers and Focus stays quiet, so nobody gets two replies. Focus answers again after Vacation Mode ends, but only to messages that arrive after that. Messages that came during your vacation do not get a Focus reply.

Vacation Mode needs the Slack user token scopes `chat:write` and `search:read`. Without `chat:write` it sends nothing and says so in the panel and in Settings. Without `search:read` it still answers one-to-one messages and shows a note that mentions need that scope; the status keeps counting replies. "Check again" tries mentions again after you add the scope. "Check again" does not skip a wait that Beth set after a failed send or a Slack rate limit. After you fix a Slack problem, press "Check again". Safe Mode pauses Vacation Mode, so it sends nothing until you press Resume. The banner and the status then say that it is paused. Beth saves who it answered (chat and thread ids and times, no message text) in `vacation.json` under `~/Library/Application Support/Beth/`, and removes it when Vacation Mode turns off. Beth notes a reply before it sends it. If Beth does not learn whether Slack took the reply (for example it quits during the send, or the connection drops) and you then quit or restart Beth, it does not send that reply again, so in rare cases that person gets none. If you have more direct messages than Beth reads (600), Beth says so, because some people may get no automatic reply.

### Focus auto-reply

Turn on "Focus auto-reply" in the menu bar panel or in Settings → Notifications. The menu bar panel first shows the reply and asks you to press "Turn on". Turning it off is one click. It is off by default. While it is on, Beth answers each new one-to-one Slack message with a short note, sent as you: that you are focused and that Beth will notify you. If you turn on "Include task name", it also says which TMetric task you work on and since when. By default the note reads: "Hey, Sam is focused right now. I will notify them. My name is Beth, by the way." (with your own first name instead of Sam). With the task name on, it reads "Hey, Sam is focused right now. Working on <task> since <time>. I will notify them. My name is Beth, by the way." The time follows your Mac's region settings (for example 9:05 AM or 09:05).

You can change the note in Settings → Notifications, under Focus. "Pronoun in the reply" is They / them, He / him or She / her (They / them is the default). It is used when Beth speaks about you without your name and when it says it will notify you. "Reply text" replaces the whole sentence. Write {subject} (your name and "is", or "they're", "he's", "she's"), {object} (them, him, her) and {activity} (the task part, empty when "Include task name" is off). Your text is sent as you typed it, instead of the default sentence. Leave it empty, or only spaces, to use the default text; the field shows the default text while it is empty. "Use the default text" clears it. It holds at most 500 characters on one line, and the preview below it shows the result at once.

Settings → Notifications shows a live preview of the exact note. It uses your running TMetric task, or a sample task when no timer runs. "Include task name" is off by default, so the note says only that you are focused. Turn it on to add your running TMetric task name and its start time. It does not answer group messages, channels, bots, Slackbot or Slack Connect chats with people outside your workspace (if Slack cannot say whether someone is from outside, for example without the `users:read` scope, Beth does not answer them), and only answers messages that arrive after you turned Focus on. Beth keeps working with all windows closed while Focus is on.

Each person gets at most one auto-reply per Focus session. Once Beth has answered a chat, or has seen your own message in it, it sends no more auto-replies there until you turn Focus auto-reply off and on again. This also holds after you restart Beth. If Beth does not learn whether Slack took a reply and you then quit or restart Beth, it does not send that reply again, and the person still shows under "Waiting for your reply".

This needs the optional Slack user token scope `chat:write`. When you turn Focus on, Beth checks the scopes of the token. Without `chat:write` it sends nothing and says so in the panel and in Settings. After you add the scope, or fix any other Slack problem, press "Check again" in the panel or in Settings.

Each answered person shows in the Inbox under "Waiting for your reply" and stays there until you reply to them in Slack. Opening the message in Slack does not remove it. If you answered another way, for example by phone or in a huddle, select the row and press E, or right-click and choose "I replied elsewhere, dismiss". Beth then forgets that message and counts it no more; a later message from the same person gets no new auto-reply until you turn Focus auto-reply off and on again. Beth keeps only names and timestamps on your Mac, never message text.

When you switch your TMetric task, start a timer, or stop it, Beth checks who you have still not answered. If anyone waits, it says their names out loud and shows a banner with up to three names ("Ann, Bo, Cy and 2 others"). "Show" opens the first waiting message in the Inbox. Spoken reminders are on by default. Turn them off with "Speak Focus reminders" in Settings → Notifications. They work even when "Read agent alerts aloud" is off, use your chosen voice language (Settings → Voice), and stay silent during quiet hours. Press "I'll get to it later" to stay quiet until your next switch; the Inbox items stay.

To save requests to Slack, Beth skips chats with no new activity, asks Slack only for messages newer than the last ones it saw, follows at most 50 waiting people, and pauses all Slack checks while Slack asks Beth to slow down.

Notifications are on by default. Message text in the notification is off by default; you can turn that preview on if you want it. If the token does not include history access, Beth shows only "New message" instead of the preview.

## Your saved files

If Beth cannot read its file of local tasks or of Inbox choices (done and snoozed items), or the file is damaged or from a newer Beth, Beth leaves the file as it is and saves nothing to it. The Inbox shows a warning with the file's path. Quit Beth, move or repair the file, then open Beth again.

## Quiet hours

In Settings → Notifications, turn on "Quiet hours (no notifications)" and pick a start and end time. The default is 22:00 to 7:00. During quiet hours Beth sends no Slack, task or agent notifications. Everything still shows up in the Inbox.

A remote connector request that needs your approval still notifies during quiet hours and while muted, because it waits for your answer. A macOS Focus can still hide it.

### Mute now

Click "Mute notifications" at the bottom of the menu bar popup and pick "For 1 hour", "For 4 hours" or "Until I turn it off". Beth then sends no notifications and speaks no alerts, like quiet hours. Remote connector approval requests still notify. Items still show up in the Inbox. The button changes to "Unmute" and shows when the mute ends. Click it to turn notifications back on. The mute stays when you restart Beth.

## Voice

You can talk to Beth. Turn it on in Settings → Voice. It is off by default.

Hold the push-to-talk key (right ⌥ by default, or right ⌘, ⌃ or ⇧), speak, and let go. If you press any other key while you hold it, for example to type a special character with ⌥, Beth drops that hold and runs nothing. A small capsule shows what Beth hears. Speech is turned into text on your Mac. Nothing is sent anywhere. The first time, Beth may need to install the speech model; macOS downloads it from Apple once.

Beth comes to the front only when a command shows something, such as a screen or a sheet. Commands like "turn on focus", "stop timer" or "add task" leave you in your current app.

If the microphone stops while you hold the key, the capsule says so instead of showing "Listening". This happens when no sound arrives for 3 seconds or speech recognition ends early. Changing the audio device, for example connecting AirPods, restarts the microphone on its own.

What happens when you let go:

- If the cursor was in a Beth text field or the terminal when you started, the words are typed there. Beth never presses Return for you.
- Otherwise, with "Run commands" (the default), Beth runs the command you said. The whole sentence must match. If it does not, Beth says it did not understand and does nothing. It does not open the command palette with your words.
- With "Dictate only", Beth shows the text so you can copy it.

Phrases you can say with "Run commands":

- "Open inbox", "show tasks", "go to agents" and the same for every section.
- "Open voice settings" and the same for every Settings tab.
- "Show terminal" and "hide terminal".
- With the Inbox open: "next", "previous", "first", "open", "done", "snooze" (one hour) and "snooze until tomorrow". They do the same as the J, K, ↵, E and H keys. A "waiting for your reply" item can only be dismissed on screen.
- With the Inbox, Tasks, MCP or Plugins open: "filter <words>" types the words into that screen's filter or search field. "Clear filter" empties it; on Tasks it also resets the filter menu.
- "Add task <title>" adds a task to your Beth Inbox.
- "Undo" reverses the last Inbox done or snooze (by voice, key or menu), or the last voice "add task", terminal show or hide, or notification mute. It goes back one step only.
- The exact title of a command palette item, such as "jump to waiting agent", "refresh tasks" or "close terminal tab". For a task or project, say the whole title.
- "Turn focus on", "turn focus off", "turn vacation on" and "turn vacation off". "Focus" or "toggle focus" alone does nothing.

Some things ask first. Focus, Vacation Mode, "start timer <note>", "stop timer", refreshing a pinned widget, closing a terminal tab, starting Claude in a project and toggling the Dock icon show a card that says exactly what will happen. Let go of the key, then hold it again and say "confirm", or click Confirm. Return also works while the card has keyboard focus, after a short moment. If you click somewhere else, Beth does not take the keyboard back; click the card first. Before it closes a terminal tab, the card names the tab, and Beth closes nothing if you switched to another one. Say "cancel", "stop listening", press Esc or click Cancel to drop it. The card closes by itself after 15 seconds and nothing changes. Saying "turn focus on confirm" in one go does nothing.

Voice never approves a repository, changes tokens, uninstalls Beth, deletes Insights data or resets or drops anything in git. Saying "add token" or "uninstall Beth" only opens the right screen.

You can also reply to an agent, control the timer and speak German:

- "Reply to <agent>: run the tests" or "tell <agent> to skip that test". Beth shows the agent and the text in a sheet and on a confirm card. Click Send or Confirm, or say "confirm" within 15 seconds. Return does not send. Say "cancel", press Esc or click Cancel to close both. It works for agents that run in a herdr pane. It refuses, and sends nothing, when more than one agent, open session or Claude process shares the folder. Beth refuses text that looks like a token or key.
- "Start timer <note>" or "stop timer", when a TMetric timer is linked. Beth shows the confirm card and checks the timer again before it acts. "Start timer" without a note opens a sheet that asks for one.
- In German, say for example "gehe zum Posteingang", "öffne die Einstellungen", "Fokus einschalten", "Urlaubsmodus ausschalten", "bestätigen", "abbrechen", "nächster", "erledigt", "bis morgen zurückstellen", "filtern nach <Wort>", "Filter löschen", "neue Aufgabe <Titel>", "starte Timer <Notiz>", "stoppe den Timer" or "antworte an <Agent>: weiter".

Language: in Settings → Voice, the picker lists every language your Mac's speech recogniser supports, with names in your language. The default is your Mac's language if supported, otherwise English. Your earlier English or German choice is kept. Commands work in English and German. In other languages the words still work for typing, but commands are not understood.

While the capsule shows a message or a result, Esc or its Close button closes it; Esc in other windows is never taken. While you speak, use Cancel or tap the key. Errors and blocked messages stay until you close them, and VoiceOver announces each step (listening, finishing, what you said, errors).

### Voice Control

Voice Control listens all the time, so you do not have to hold a key. Turn on voice input first. Then start it with ⌃⌘V (menu Go → Start Voice Control), the toolbar button, or "Voice Control" in the menu bar panel. It works in English and German.

Beth is always off when it starts. It never opens the microphone by itself.

While it is on you see three signs:

- A small "Voice Control" window shows the state, the sound level, what Beth heard and what it matched. It has Stop, and Cancel or Undo when there is something to cancel or undo. Closing the window also stops listening.
- A microphone symbol sits next to the Beth icon in the menu bar.
- The toolbar button turns red.

You say the same phrases as with push-to-talk. Pause after each one. Say "confirm" or "cancel" to a confirm card, or click it. Messages and cards from Voice Control never take the keyboard from what you are typing.

More phrases for Voice Control (most also work with push-to-talk):

- "Scroll down", "scroll up", "scroll to top", "scroll to bottom" move the list or page you are on. Scrolling also works while a sheet or the command palette is open.
- While Voice Control is on, rows in the Inbox and Tasks show a number. Say "item three" or "select 3" to select that row.
- "What can I say" opens a list of commands, grouped by whether they run at once, can be undone, ask first or only open a screen. Say "cancel" or press Esc to close it.
- "Type" followed by words puts those words into the Beth text field your cursor is in. Beth never presses Return. It never types into the terminal or a password field, and not while a dialog or confirmation is open.

In German say "nach unten scrollen", "ganz nach oben", "Eintrag drei", "was kann ich sagen" or "tippe …".

To hear what happened, turn on "Speak command feedback" in Settings → Voice. It is off by default. Beth then says the matched command, the confirm question or the problem, and stops listening while it talks. Speech that matches no command, or names no known agent, stays silent: Beth only shows it. Holding the push-to-talk key or answering a confirm card cuts the voice off.

Stopping it also drops a waiting confirmation. Changing the voice language stops it.

Stop it with the same button, menu item or shortcut, with Stop or by closing the window, or by saying "stop listening" or "exit voice control". It also turns itself off when the screen locks, the Mac sleeps, you switch users, or no command has matched for 5 minutes.

Limits:

- When Beth is not in front, only "show Beth" and "stop listening" work. Everything else is ignored.
- While a sheet, dialog or the command palette is open, only "cancel", scrolling and "stop listening" work. "Cancel" closes the command palette, the command list, Beth's run and start sheets and the agent reply sheet. It does not close a task start that is already running; the window says to wait for it to finish. For other dialogs it says to close them by hand. A reply to an agent can still be confirmed.
- Beth stops listening while it speaks an alert or feedback, and for a moment afterwards.
- Holding the push-to-talk key pauses Voice Control. It resumes when the push-to-talk capsule is closed or finished.

If the microphone stops, for example when it is unplugged, the window says why and listening ends. Push-to-talk keeps working.

Spoken alerts: in Settings → Voice, "Read agent alerts aloud" makes Beth say "ABC-123 agent is waiting" or "needs permission" when an agent needs you. It is off by default and stays silent during quiet hours.

Beth asks for microphone and speech recognition access the first time you use voice. Settings → Voice shows both. The key works in every app only if you allow Beth under System Settings → Privacy & Security → Input Monitoring. Without that, it works only while Beth is in front. While you hold the key, and only then, Beth also notices that another key went down, so it can drop the hold. It does not read or store which key or what you type.

## MCP servers

An MCP server is a small program that lets Beth talk to another tool. TMetric is one example. You can add other servers too.

### Adding servers

On first launch Beth asks in a bar at the top of the main window: "Beth can look for MCP servers you already set up in other tools. Look now?". Beth reads nothing until you click Look. Click Not now to skip. Beth does not ask again. If you click Look and it finds servers in Claude Code, Cursor or Claude Desktop, another bar offers Review and import to choose which ones to add. Beth only reads those files. It does not change them.

You can also add or import servers later in Settings → Accounts, under Custom:

- Discover… scans the same places again, plus MCP servers that come with your Claude Code plugins
- Add a custom MCP server, either a local program or an address on the network
- Add a custom service if you only need to store a token

When you save a server, values that look like secrets (tokens, keys, passwords) go into the Keychain, not into the settings file. Beth will show you the command it is about to run and ask you to confirm the first time. It remembers your answer after a restart. It asks again when the command, its arguments or an environment variable changes. The question shows the command and the environment variables with their values. Values stored in the Keychain show as dots; tick "Show hidden values" to read them before you click Run. A line that starts with "Warning:" means a variable can make the program load other code, or the arguments hold code to run directly or load extra code. A new value for a secret you already stored does not ask again.

You can test a server after you add it. A test checks that Beth can connect and list the server's tools.

### The MCP section

The MCP section lists your servers and their tools. Pick a tool, fill in the form, and click Run. Beth asks first before any tool that may change something, and warns you when a value looks like a secret. Results stay in memory only.

After a run you can:

- Send to Claude in terminal. Beth shows the full text, the folder and the model, and asks every time. Claude opens in plan mode, so it cannot change anything without you.
- Pin… a read-only tool as a widget, in the Inbox, the menu bar, or both. It refreshes every 1, 5, 15 or 60 minutes. It can notify you when the result changes; the notification never shows the result itself. Pinning allows Beth to run that tool with those arguments automatically. A widget without this approval (for example one pinned with an older version, or whose tool or arguments changed) does not refresh by itself: its card says so, and "Approve…" allows it. A menu bar widget that needs approval also shows in the Inbox under Pinned until you approve it. The Refresh button always runs it once. Turn these off in Settings → Notifications with "MCP widget changes".

### Logging in to a server

Some servers on the network need you to log in. The server then shows "Needs login" and a Log in button. Click it, and a login page opens in a small browser sheet. When you are done, the tools load. The login is kept in the Keychain and renewed by itself. Use Log out to remove it. If you cancel, nothing changes. If the login page sends an answer back that names a different login server, Beth refuses it and saves nothing.

A server with its own fixed access token does not need this. Some servers cannot be logged in to yet; Beth says so.

A single answer from a server can be at most 1 MB. A bigger one fails that request and ends the connection. Beth connects again on the next call, so anything the server remembered during that connection is lost. A long session can send more than that in total. If you click Connect while a server is still connecting, Beth starts over.

## Plugins

The Plugins section lists the Claude Code plugins and skills on your Mac, with their commands, skills, agents, hooks and MCP servers. Beth only reads them.

Click Run on a command or skill to start it in a new Claude tab. Beth shows the exact text first. You can also run them from the command palette.

You can enable, disable, update, install and uninstall plugins. Beth runs the `claude plugin` command for this, and shows you the exact command and asks first. Beth finds the `claude` command through your normal shell PATH first, then in common places (`~/.claude/local`, `~/.local/bin`, Homebrew, npm, bun, Volta, asdf, mise, nvm, fnm). AI resolve and Ask Claude use the same lookup. Only install plugins you trust: they can run code on your Mac.

## Insights

Insights suggests small changes that could save you time. It looks at your skills, your AI sessions (Claude Code, T3 Code, Cursor and Codex), your git history and your installed apps. Then it lists ideas such as "Create a skill", "Adjust a skill", "Remove a skill", "Install an app", "Automate a step", "Fix a recurring failure" and four workflow ideas (see "Workflow ideas" below). Beth only suggests. It never changes anything by itself.

It is off by default. Turn it on in Settings → Insights with "Productivity insights". The Insights section then shows in the sidebar (⌘0). Turn it off the same way. Beth asks "Turn off and delete insight data?" first. If you agree, it stops any scan and deletes all stored insights. If you cancel, it stays on.

What Beth reads:
- Skills: the Claude Code skills folder in each Claude config folder, and skills inside your chosen folders.
- AI sessions, from the last 30 days: Claude Code logs in each Claude config folder, Cursor agent transcripts in `~/.cursor/projects`, Codex logs in `~/.codex/sessions`, and your own messages in T3 Code's local database (`~/.t3/userdata/statev2.sqlite`, opened read-only). A tool you do not have is skipped. T3 Code messages that Claude Code or Codex already logged are counted once.
- Git history: the last 30 days of commits (no merge commits) in the git repositories under your chosen folders.
- Installed apps: the app names in `/Applications` and `~/Applications`, and the Homebrew list when `brew` is installed.

Beth finds your Claude config folders by looking for `.claude` and `.claude-*` in your home folder. Besides those and the AI session places above, it reads no other file in your home folder.

You choose the folders in Settings → Insights. Use "Add projects folder" or "Add folder…". The list starts empty. The folders you add only set where Beth reads git history and project skills. AI sessions (`~/.claude`, `~/.cursor`, `~/.codex`, `~/.t3`), global skills and installed apps follow their own switches and are read even when you add no folders. You can turn off each of the four sources on its own. "AI sessions" is one switch for all four tools.

What Beth never reads:
- Files and folders named `.env` or `.env.*`, `.netrc`, `.npmrc`, `.pypirc`, `kubeconfig`, `.ssh`, `.aws`, `.gnupg`, `.kube`, and `gh` inside `.config`
- Files ending in `.pem`, `.key`, `.p12`, `.pfx`, `.jks`, `.keystore`, `.kdbx`, `.tfvars` or `.tfstate`, and the files `.pgpass`, `.git-credentials` and `.credentials.json`
- Names that start with `id_`, `credentials` or `service-account` (for `.json` files), and names with "token", "secret", "credential", "password" or "private" in them
- The inside of `.git` folders. Git history comes only from `git log`.
- Links to any of these places. If a link points into one, Beth skips it.

Beth does not open these, and does not check their size. It only counts them. The header shows "Skipped N protected files". Git repositories that Beth may not run git in yet are skipped too. The header shows "Skipped N repositories that need approval". Approve them in Projects, then scan again.

Everything stays on your Mac. Nothing is uploaded. Beth keeps counts, short labels and file paths, with anything that looks like a secret replaced by `[hidden]` or left out. It does not keep the text of your prompts or answers. The only thing that leaves Beth is what you send with Send to Claude, after you confirm it.

Privacy Guard: before Beth keeps a title, a label or an example, it swaps personal data for placeholders. It runs on this Mac only. Nothing is downloaded or sent. Settings → Insights → Privacy Guard (shown when Insights is on):
- "Mask personal data" (on by default) masks email addresses (`<EMAIL_ADDRESS_1>`), phone numbers (`<PHONE_NUMBER_1>`), payment card numbers (`<CREDIT_CARD_1>`), IBANs (`<IBAN_1>`), US Social Security numbers (`<US_SSN_1>`) and IP addresses (`<IP_ADDRESS_1>`). Card numbers must pass the Luhn check and IBANs the ISO 13616 check, so random digits stay visible. Dates, times, version numbers, ports, line numbers and `127.0.0.1` are left alone.
- "Mask names of people and places" (on by default) uses Apple's on-device language model to find names (`<PERSON_1>`) and places (`<LOCATION_1>`). Words that look like code (file paths, `camelCase`, `snake_case`, keywords) and all-lowercase text are skipped. The model can miss a name or flag a wrong word.
- The same value gets the same placeholder inside one title and its examples, so an idea stays readable. The numbers can differ between two ideas.
- "Always mask these terms" masks your own words (a client or project name) as `<DENY_1>`, ignoring upper and lower case, whole words only. It works even when the two switches above are off.
- "Never mask these terms" keeps a value you list visible when it matches exactly (ignoring case), for example a public support address or a city. An always-mask term wins over a never-mask term. A never-mask term never changes how secrets are hidden: tokens, passwords and secret file names are always replaced by `[hidden]`.
- Limits: phone numbers need a `+` country code or a US format like `(212) 555-0142`. US Social Security numbers need dashes. Images and other binary content are not scanned. Beth does not find names inside words like `john_smith`.

Workflow ideas: Beth counts the same thing happening in several sessions, across tools, and suggests one fix for each:
- "Repeated workflow" (Create a reusable workflow): the same two steps in a row in at least 3 sessions. Suggests a reusable skill or workflow.
- "Recurring correction" (Encode a rule): you correct your agents the same way ("don't use …", "use … instead", "no, …") at least 3 times in at least 2 sessions. Suggests a line in `AGENTS.md`, a lint rule or a skill update.
- "Failing command" (Add a guardrail): the same build, test or lint command fails at least 3 times in at least 2 sessions. The row says when it stalled (3 or more failures in one session). Suggests a pre-check, hook or fix. Only Claude Code and Codex logs show failing commands.
- "Periodic check" (Make it a routine): the same review, audit or status check on at least 3 different days over at least 7 days. Suggests a routine or scheduled task.

One repeated thing gives one suggestion. Each row says which tools it came from, for example "Seen 7 times across Claude Code and T3 Code in 30 days". Beth shows short, cleaned-up words of what you asked, never the full text.

The Insights list:
- The header shows "Last scan …" (or "Not scanned yet") and a Scan now button. If a tool's data could not be read (for example T3 Code's database is busy or damaged), it also shows "Could not read: T3 Code (database busy)". Scan again later. Beth reads T3 Code's database with its small `beth` helper, in a separate process, with a 20 second limit. If the helper is missing, crashes or takes too long, the header says "Could not read: T3 Code (reader failed)" or "(reader took too long)", and Beth itself keeps running.
- When nothing is found and no folders are chosen, you see "No folders chosen yet" and an Open Insights settings button. AI sessions, global skills and apps are scanned without folders, so only git history and project skills wait for a folder. When a scan finds nothing, you see "Nothing to suggest yet".
- Each row shows a title and a badge for the kind (workflow ideas also show their category). Below it: "Seen N times in D days" (workflow ideas list the tools too: "Seen N times across Claude Code and T3 Code in D days"), the estimate, up to 3 examples, and "Relates to: …" when another suggestion is linked.
- The biggest estimate comes first.
- Send to Claude shows the whole prompt, the folder and the model each time, and asks "Send this suggestion to Claude?". On Send, Claude opens in plan mode in a new terminal tab. The button is off when the prompt looks like it holds a secret.
- Done means you made the change. Dismiss hides the suggestion. A dismissed suggestion stays hidden after the next scan.

Estimates are estimates. Beth counts how often something happened, then multiplies by a fixed guess of minutes for that kind of suggestion. It shows "~N min/week, estimate". Some suggestions, such as removing a skill or merging overlapping skills, have no estimate. Beth shows no scores and no percentages.

After you click Done, Beth checks again. The row shows "Checking again on <date>", 7 days later. On the first scan after that date, it counts the same thing over the 7 days since you clicked Done. You then see "Before 9/week, after 1/week", or "No change, consider adjusting." when it did not go down. This works for the workflow ideas too: Beth counts the same repeated steps, correction, failing command or check again.

Schedule: choose "Manual only" (the default), "Daily" or "Weekly" in Settings → Insights. While Beth is running, it checks every hour whether a scan is due. You can always use Scan now. Beth sends no notifications for Insights.

## TMetric timer

TMetric is not connected with a token typed into Beth. It goes through a local MCP server.

In Settings → Accounts → TMetric, pick an MCP server, or import one from Claude Code, or add one by hand. Beth currently works with the TMetric MCP server. "Add manually" fills in a template with placeholders (name, command, path, API_TOKEN): replace them with the values of your server. The usual setup is a `node` command that runs the server, with your API token stored as a secret. After you choose a server, use Test. If Beth asks you to confirm the command, review it, then click Run and test.

Once it is connected, the menu bar and the Time section show the running timer. You can stop it (Beth asks you to confirm) or start one with a short note about what you are working on.

## Remote connector

Beth can let a remote MCP client (an AI assistant or bot that supports custom remote MCP servers) read a short summary of your day. It is off by default. Set it up in Settings → Remote connector.

- Beth only listens on your own Mac. To reach it from the internet, run your own tunnel and paste its public `https` address into Settings. Beth then shows the URL to give the client.
- In your client, add a custom remote MCP server (Streamable HTTP), paste the URL and send the header `Authorization: Bearer <token>`. The token is shown in Settings. Rotate… makes a new one; the client then needs the new token too. The Copy button next to the header works as soon as a token exists and always copies the current token.
- Pick which tools the client may use. "Get agent status" and "List today" only read. Choose "Counts only" or "With titles" for how much they share. Anything the client reads may be kept in its chat history.
- "Add task" lets the client add a task to a list in Beth. It is off by default. Every time the client uses it, Beth shows a notification with the task, and you click Approve or Reject. No answer within 2 minutes counts as no. If Beth cannot show the notification (for example, notifications are not allowed), the request is refused right away. Added tasks appear in the Inbox under Tasks. Press E to remove one when it is done.
- Tasks added through the connector show "Remote connector" as their origin, plus the client's name when the client sends one, for example "Remote connector (Example Client)". The name is only shown, never trusted.
- The call log lists which tools were called and how it went, never what was sent.

Turning the connector on asks for notification permission, and Settings shows a red notice when notifications are not allowed.

## Settings, accounts and secrets

Settings is a section in the main window. Open it from the sidebar, the menu bar panel, the window toolbar, or with ⌘,.

- General: launch at login, Dock icon, tooltips, updates, global hotkey, the `beth` command, and Uninstall at the bottom in red.
- Accounts: GitHub, GitLab, Linear, Slack and TMetric, with the token scopes each one needs, plus custom servers.
- Tasks: Start task options (worktree, herdr tab, label, Linear state, team to repository, branch names), your task labels with their colors and order, and an alert switch for each label.
- Workspace: terminal appearance and font size, projects folder and how deep to look, protected branches, and the editor Beth opens projects in.
- Agents: monitoring, the terminal app, Claude Code hooks and the agent notification switch.
- Models: an optional Claude model for launched sessions and for background runs, and the AI features: AI resolve in the conflict resolver and the Ask Claude tab on tasks.
- Notifications: the notification permission notice, notification switches, quiet hours, a test notification, Vacation Mode (with its away message, return date and preview), Focus auto-reply (with its reply text and spoken reminders) and Silence for each section.
- Calendar: reminders, lead time and which calendars to include.
- Voice: voice input, push-to-talk key, language and permissions.
- Insights: the on/off switch, sources, schedule, folders and Privacy Guard.
- Remote connector: the connector, its port, token, tools and call log. Port changes apply when you leave the field, press Return or switch the connector on.
- Diagnostics: the health of the parts Beth watches and any part that is paused or stopped, recent crash reports, and system diagnostics (hangs and heavy resource use that macOS reports).

### Models

Beth does not choose a Claude model for you. Every session Beth starts (Open Claude, the command palette, MCP, plugins, insights, Start task) and every background run (AI resolve, Ask Claude on tasks) uses the model from your own Claude Code settings, and Beth adds no model option.

Open Settings → Models only if you want to override that. There are two settings: "Launched sessions" (sessions Beth opens in a terminal) and "Background runs" (AI resolve and Ask Claude). Each one starts as "Claude Code default". Pick a model from the list or choose "Custom model ID…" and type one. "Use the Claude Code default for all" removes both overrides. Screens that ask before sending text to Claude show "Claude Code default" on the Model line when you have not chosen a model.

Under AI features you turn on AI resolve and the Ask Claude tab. Both are off by default, and each use shows what is sent and waits for you.

If you saved a model before, Beth keeps it. A saved Opus (launched sessions) or Sonnet (background runs) that was only the old built-in choice becomes "Claude Code default".

### Secrets

Tokens and other secrets live in the macOS Keychain, the password store on your Mac. Beth keeps all of them together in one item, so macOS asks for permission once. In Keychain Access, look for the service `io.github.hcuffy.beth` and the account `beth.vault`. That single item holds every token, custom server secret and MCP login. Older per-service items, such as `integration.github`, are moved into it the first time Beth reads them and then deleted.

Do not delete the `beth.vault` item unless you want to lose every saved token at once. After you save a token, Beth fetches from that service right away. The account row then shows Connected, or Not working with the error. To remove one token, use the Remove button in Settings → Accounts. Beth then rewrites the item without that token.

Beth does not put tokens in ordinary settings files, in logs, or in the project folder. The list of custom servers (without the secret values), Inbox done, snooze and seen marks, pinned widgets, remote connector tasks, the remote connector call log, your insights (`insights.json`) and the people waiting for your reply under Focus auto-reply (names and times only, `focus-pending.json`) and who Vacation Mode answered (chat and thread ids and times only, `vacation.json`), which server commands you confirmed (as hashes, `confirmed-commands.json`) are saved under `~/Library/Application Support/Beth/`.

## Updates

Beth checks GitHub for a new version about once a day, and says so in a banner at the top of the window and in a notification. The check asks GitHub for the list of Beth releases. It sends nothing about you or your Mac, only the usual network address and the Beth version in the request.

Open Settings → General → Updates to change this, or choose Check for Updates… in the Beth menu.

- **Channel:** Stable gets tested releases only. Beta also gets early builds, which may have bugs, and moves to the stable release when it comes out. If you run a beta build, Beth starts on Beta. Switching from Beta to Stable never goes back to an older version; Beth waits for a newer stable release.
- **Check for updates automatically:** on by default. Turn it off and Beth only checks when you press Check Now.
- **Download and install updates automatically:** on by default. Beth downloads and checks a new version in the background and installs it when you quit Beth. The next start uses the new version. If you turned it off before, it stays off. It needs **Check for updates automatically**.
- **Update and Restart:** in the banner or in Settings. Beth downloads the new version, checks it, replaces itself, and opens again. The old version is kept in `~/Library/Application Support/Beth/updates/previous` until the next update. If the update is interrupted, Beth is still in its folder, either the old version or the new one.
- **Later** hides the banner until you check again by hand or open Beth again. **Skip This Version** stops automatic reminders about that version; Check Now still shows it.

Releases that are not signed by Apple (all betas for now) are a new app for macOS each time. After such an update macOS may ask again for Keychain, calendar or microphone access. Allow it again.

Beth installs an update only when the download matches the signature that came with the release. Just before it replaces itself, Beth checks again that the new app did not change. If the signature is missing or wrong, or the app inside is not Beth, nothing is installed and Beth says why.

Betas up to 0.1.0-beta.8 cannot install updates by themselves. Install the next version by hand once. After that, Beth can update itself.

Beth cannot replace itself when it runs from a folder it cannot write to, or straight from the disk image. Move it to Applications first. A build without an update key, and a development run, show the release page instead of installing.

## Diagnostics and crash reports

macOS writes a crash report when Beth crashes. It keeps them in `~/Library/Logs/DiagnosticReports`. Beth reads its own reports there, so you can see what went wrong.

- The next time you open the main window after a crash, Beth shows the newest report once.
- Settings → Diagnostics lists up to 20 recent reports, from about the last 30 days. Choose Show to open one.
- A report shows the Beth version, the time, the likely feature, the error and the first 12 steps that led to it.
- Copy report puts a cleaned text on the clipboard. Your home folder is written as `~`, and IDs and text that looks like a secret are removed.
- Open in Console opens the original file from macOS. That file is not cleaned, so check it before you share it.
- Beth never sends a report anywhere. Sharing it is up to you.
- If macOS hits an internal error inside Beth, Beth now quits instead of carrying on half broken.

macOS also tells Beth about hangs (the window stops answering), crashes, heavy CPU use, heavy disk writing and slow starts, usually a day later. Settings → Diagnostics → System diagnostics lists the newest 10 of them, with the time and a short line such as "Hang, 3.5 s". Beth keeps at most 50 on this Mac, cleans them like crash reports (no home folder, no IDs, no secret-like text), and never sends them anywhere. **Clear system diagnostics** deletes them.

## When a part stops working

Beth checks Slack on its own. If Slack fails for a short time (no network, a Slack outage), Beth tries again after 30 seconds, then 2 minutes, then every 5 minutes. If Slack tells Beth to wait, Beth waits that long. After five failures in a row, Beth says Slack has stopped, but still tries once every 5 minutes and carries on by itself when Slack answers again.

If Slack rejects the token or the token is missing a permission, Beth stops at once. It does not keep asking Slack with a token that cannot work.

When Slack has stopped:

- A red notice shows at the top of the Slack list, for example "Slack stopped: Slack rejected the token."
- The menu bar panel shows the same notice in place of the Slack messages. Beth does not show old messages there.
- **Retry** tries again now. The Refresh button in the Slack list does the same.
- **Copy report** copies what happened. Text that looks like a secret is removed.
- **Open settings** opens Settings → Accounts, where you can fix the token.

Settings → Diagnostics → Feature health lists the parts Beth watches and any part that is paused or stopped. It says if each one is running, trying again, stopped or paused. **Resume** starts a stopped or paused part again. **Copy report** is there when Beth has a report for it.

Beth watches its other background checks the same way: tasks, TMetric, calendar reminders, MCP widgets, Focus, Vacation Mode, Claude Code sessions, Insights and update checks. They also stop when Safe Mode pauses them, and **Resume** starts them again. Tasks and TMetric also stop after repeated failures or a rejected token. After repeated failures they keep trying every 5 minutes; after a rejected token they wait for you. Update checks, calendar reminders, MCP widgets, Focus and sessions never stop on their own because of a failed check; they try again at the next time.

### The helper, the remote connector and MCP servers

If one of these cannot start, Beth no longer fails quietly:

- The `beth` command helper stops when its socket is blocked, for example by another copy of Beth or by a file in the way.
- The remote connector stops when the port is already in use or the token cannot be saved to the Keychain.
- MCP servers stop being started again by themselves after a server cannot be started or keeps failing. You can still connect a server by hand.

When one of these has stopped, a red notice shows at the top of the main window, and the menu bar panel shows the same notice. It says what went wrong, for example "Remote connector stopped: Port 8765 is already in use." **Retry** starts the part again. **Copy report** copies what happened. **Open settings** opens the settings for that part: General for the helper, Remote connector for the connector, and Accounts for MCP servers. Changing the connector's port or turning it off and on also clears the notice. The three parts are listed in Settings → Diagnostics → Feature health, with **Resume**.

Beth starts again by itself the next time it opens.

## Uninstall

Settings → General → Uninstall… removes Beth from this Mac.

1. If a Claude session is still running, Beth asks "A Claude session is still running. Continue?" first. Choose No to stop the uninstall. Choose Yes to go on.
2. One window asks "Are you sure?" and lists what Beth found, each with a checkbox. All are checked. Uncheck what you want to keep.
   - Beth's hooks in Claude Code settings. Only Beth's entries go. Your other settings and hooks stay, and a `.beth-backup-` copy is saved first.
   - Launch at login.
   - The `beth` command link in `~/.local/bin`, if it points into Beth.app.
   - The local signing certificate that Beth's build script can create, with its private key.
   - Privacy permissions for calendar, microphone and speech recognition.
   - Beth's data folder `~/Library/Application Support/Beth/`, with conflict backups.
   - Caches, web storage and saved window state that macOS keeps for Beth.
   - All of Beth's settings.
3. Click Uninstall. Beth removes the checked items, moves itself to the Trash and quits. There is no undo.

If Beth cannot remove its hooks, or cannot read a Claude Code settings file, the uninstall stops there. Nothing else is removed and Beth stays installed. Fix the file and try again, or uncheck Beth's hooks to skip this step.

Beth always keeps: your tokens and other Keychain items (the `beth.vault` item described under Secrets), every `.beth-backup-` copy, and your shell profile. If you added Beth's folder to `PATH` in `~/.zprofile`, remove that line yourself. If something cannot be removed, Beth shows what failed before it quits.

## Troubleshooting

**Beth crashed.** Open Settings → Diagnostics to see the report. See [Diagnostics and crash reports](#diagnostics-and-crash-reports).

**Beth freezes or does not react to clicks.** Force quit it in Activity Monitor, then open it again. If it keeps quitting while it starts, Beth uses [Safe Mode](#safe-mode). To reset your settings, hold ⌥ Option while you open Beth, and keep holding it until the menu bar icon appears. You can also run `open /Applications/Beth.app --args --reset-settings` (use `~/Applications` if you installed with `make install`), or click **Reset settings…** in the Safe Mode notice. Beth saves a copy of your settings in `~/Library/Application Support/Beth/settings-backups`, then starts with the default settings. If the copy cannot be saved, nothing is reset. Your tokens, accounts and local tasks stay. You need to set your choices again, such as the projects folder, protected branches and approved repositories.

**Beth says an update cannot be installed.** Read the message in Settings → General → Updates. If Beth runs from the disk image or a folder it cannot write to, move it to Applications and open it from there. If the signature is missing, download the release from the GitHub Releases page yourself. If GitHub says it is limiting requests, try again later.

**I do not see Beth in the menu bar.** Check that Beth is running. Open it from the folder where you installed it if needed. If you just rebuilt the app, `make install` quits the old one and opens the new one.

**macOS keeps asking for calendar or Keychain permission after every rebuild.** This happens when you build Beth yourself, and after an update to a release that is not signed by Apple. macOS sees each new build as a different app. The README explains how to create a local signing certificate once, so that rebuilds keep your permissions.

**Notifications never appear.** In Settings → Notifications, look at the notice at the top. Click Allow notifications, or Open Notifications settings if macOS blocks Beth, and allow Beth there. Also check that quiet hours are not on.

**A section is missing from the sidebar.** Sections only appear once their service is set up. Add the token in Settings → Accounts, turn on meeting reminders and allow calendar access, or turn on an MCP server.

**macOS asks for your Keychain password and you choose Deny.** Beth then stops asking, and the services that need a token stay disconnected. To be asked again, quit and open Beth, or save a token in Settings.

**Insights says it skipped repositories.** Those repositories need approval before Beth runs git in them. Open the project in Projects and approve it, then use Scan now.

**Insights shows nothing.** Add a folder in Settings → Insights, and check that the sources you want are on. Insights also needs enough history before it suggests anything.

**Calendar access is denied.** In Settings → Calendar, use Open Privacy & Security settings, and allow Beth to access your calendars.

**A project says I must approve it, or git buttons are disabled.** Open the project and approve it. Beth will not run git commands in a folder until you do.

**I cannot push my branch.** If the branch is protected (`main`, `master`, `trunk`, `develop`, or another name you added), Beth refuses the push. Open a pull request instead. If git itself reports an authentication error, that is your GitHub or GitLab login, not Beth.

**A pull or rebase is stuck.** Open the project. Use Resolve… if there are conflicted files, or Abort to return to the previous state. Abort discards your edits and resolved files, and asks you first.

**Agent status looks late or wrong.** Install Beth's hooks in Settings → Agents for each Claude config folder. Also check that notifications are allowed if you expected an alert.

**TMetric says it is not connected, or asks for confirmation.** Open Settings → Accounts → TMetric. Confirm the command if Beth shows it, then Test. Check that the server path is correct and that the token is saved as a secret.

**Beth quits when Focus auto-reply checks Slack.** Versions up to 0.1.0-beta.6 could quit a few seconds after start or when you opened the menu, and some people got no auto-reply. Update to the newest version. If Beth quits before you can update, turn off Wi-Fi, open Beth, turn Focus auto-reply off, then update.

**Tasks or Slack are empty.** Add the matching token in Settings → Accounts. For GitHub or GitLab on your own server, also set the base URL. For Linear issues, map the team key to a repository if Start task cannot suggest a folder.

**GitHub comments do not show on tasks.** Fine-grained GitHub tokens cannot read notifications. Use a classic token with the `notifications` scope, or check the task in GitHub.

**A remote MCP server stops answering.** After the time limit, Beth closes the connection and reconnects on the next call. The connection is closed only once, and Beth no longer quits when this happens.

**An MCP server says it needs a login.** Open the MCP section and click Log in. If the login keeps failing, log out and try again. Beth stops a login when the login server sends back more than 64 KB. It then says the answer was too large.

**The push-to-talk key does nothing in other apps.** Allow Beth under System Settings → Privacy & Security → Input Monitoring, or bring Beth to the front first.

**`beth` says Beth is not running.** Open Beth first. If the command is not found, use Install `beth` command… in Settings → General.

**A token I saved is missing after a rebuild.** See the note about permissions after a rebuild above. You can also look in Keychain Access under `io.github.hcuffy.beth`.

## Safe Mode

Beth always opens to the menu bar, also after a crash. It never stops at a question first. It notes how far each start got. A start counts as failed when Beth quits before it has run for 45 seconds after starting everything. Quitting Beth, restarting it for an update, logging out and shutting down do not count.

| What happened | What Beth does |
| --- | --- |
| One failed start | Pauses only the part that was starting, if Beth knows which one |
| Two failed starts in a row | Safe Mode: pauses Slack, tasks, TMetric, calendar, MCP servers and widgets, the remote connector, Focus, Vacation Mode, Insights, plugins, voice and Voice Control |
| Three failed starts in a row | Pauses more: only updates and the terminal start by themselves |
| Four or more | The same, and Beth suggests resetting your settings. It never resets them by itself |

To start in Safe Mode yourself, hold ⇧ Shift while you open Beth, or run `open /Applications/Beth.app --args --safe-mode`.

While something is paused, a notice shows at the top of the main window and of the menu bar panel:

- **Resume all** starts everything that is paused.
- **Resume** followed by a name starts only that part.
- **Copy report** copies the mode, the number of failed starts, the paused parts and your Beth and macOS versions.
- **Reset settings…** asks first, saves a copy of your settings, then opens Beth again with the default ones.

A paused part does not fetch or check anything by itself. Your saved data stays as it is. The next start that runs for 45 seconds ends Safe Mode.

## Coming later

These are planned, but not built yet. Details live in [`docs/PLAN.md`](PLAN.md).

- More tools for the remote connector
- A list of Linear issues that are ready for you
- A signed download or Homebrew install, so macOS does not warn the first time
