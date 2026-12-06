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

In scope: the Beth app and its build and install scripts in this repo. A `beth` command line helper is planned and will be in scope once it exists.

Out of scope: the services and tools Beth talks to (today TMetric and other MCP servers, git remotes, herdr, the macOS calendar store; later GitLab, Linear and Slack) and Claude Code itself. Report those to their vendors.

## How Beth handles secrets

- **Where secrets live:** tokens, MCP environment values, header values and secret-like arguments are stored only in the macOS Keychain, together in one item. They are stored in your login keychain, which is not synced to iCloud. Beth asks for "after first unlock, this device only", but macOS applies that setting only to the data protection keychain, which needs a provisioning profile that Beth does not have. Imported MCP servers have secret-like values moved to the Keychain automatically, and Beth refuses to write a secret-like value to its config file.
- **AI resolve** is off by default. It refuses files and content that look like secrets, and it shows what will be sent to Claude before every run.
- **Claude Code settings:** Beth shows the change and keeps a backup before it edits a Claude Code `settings.json`. If that file is a symlink, Beth writes to the real target only when it is a regular file inside your home folder.
- **Git:** write actions never run repo-local programs from git config without your approval. Force pushes and pushes to protected branches are blocked.

## Supported versions

Only the latest release and the `main` branch get security fixes.
