# Security policy

## Reporting a vulnerability

Please report security problems privately through GitHub private vulnerability reporting (repo **Security** tab > **Report a vulnerability**).

Do not open a public issue, pull request or discussion for a security problem. Include what you found, the steps to reproduce it and the impact you expect.

## What to expect

| Step                               | Target                                |
| ---------------------------------- | ------------------------------------- |
| Acknowledge your report            | Within 5 working days                 |
| Share a fix plan (or our decision) | Within 30 days of the acknowledgement |
| Fix and disclosure                 | Agreed with you once the fix is merged |

We credit reporters in the advisory if you want to be named. There is **no bug bounty**.

## Scope

In scope: the Beth app, the `beth` command line helper (`BethCLI`), the remote connector server, and the build and install scripts in this repo.

Out of scope: the services and tools Beth talks to (GitHub, GitLab, Linear and Slack with your own tokens, TMetric and other MCP servers, git remotes, herdr, the macOS calendar store) and Claude Code itself. Report those to their vendors.

## How Beth handles secrets

- **Where secrets live:** tokens, MCP environment values, header values and secret-like arguments are stored only in the macOS Keychain, together in one item. They are stored in your login keychain, which is not synced to iCloud. Beth asks for "after first unlock, this device only", but macOS applies that setting only to the data protection keychain, which needs a provisioning profile that Beth does not have. Imported MCP servers have secret-like values moved to the Keychain automatically, and Beth refuses to write a secret-like value to its config file.
- **AI resolve** is off by default. It refuses files and content that look like secrets, and it shows what will be sent to Claude before every run.
- **Claude Code settings:** Beth shows the change and keeps a backup before it edits a Claude Code `settings.json`. If that file is a symlink, Beth writes to the real target only when it is a regular file inside your home folder.
- **Git:** write actions never run repo-local programs from git config, repository hooks or nested repositories without your approval. What Beth cannot check, it does not run: that includes unfinished rebase, cherry-pick and revert state with steps other than plain picks and drops. The approval shows what was found. Beth's own reads never fetch missing objects or open a network connection. Force pushes and pushes to protected branches are blocked.

## Network and local surfaces

- **Integrations:** Beth calls the GitHub, GitLab, Linear and Slack APIs directly with tokens you add. TMetric and other MCP servers are reached through the MCP servers you configure. Tokens are sent only to the service they belong to.
- **`beth` command:** it talks to the running app over a local Unix socket in Beth's data folder, with owner-only permissions. It has no network access of its own.
- **Remote connector:** off by default. When on, Beth runs a small HTTP server that listens on `127.0.0.1` only. Every call needs the bearer token that Beth generates and stores in the Keychain. Calls are rate limited and logged locally without their payload. Write tools are off by default, and each write call needs your approval in a notification. You choose whether to expose it with your own tunnel.
- **Updates:** Beth asks `api.github.com` for the release list about once a day and sends no personal data. It downloads only from GitHub hosts over HTTPS, installs only a disk image whose Ed25519 signature matches the public key built into the app, then checks the code signature, bundle identifier and version of the app inside. It checks them and a hash of the files again just before the swap. A release without a valid signature is never installed by Beth. Both switches are in Settings → General → Updates.
- **Insights:** off by default. Local readers scan your skills, AI session files, git history and installed apps on your Mac. Privacy Guard masks personal data locally before anything is shown or can be sent. Content goes to a model only after you see it and confirm it, every time.
- **Focus auto-reply:** off by default. It sends a short Slack message as you only while Focus is on, and stores only names and timestamps of waiting people.
- **Vacation Mode:** off by default. While on, it posts your away note to Slack as you, without asking per message, in answer to new one-to-one messages and mentions. It sends at most one reply per person or thread, does not answer bots, Slackbot, your own messages or chats shared outside your workspace, stops on the return date, and sends nothing while Safe Mode pauses it. It stores chat and thread ids and times only, no message text.

## Supported versions

Only the latest release and the `main` branch get security fixes.
