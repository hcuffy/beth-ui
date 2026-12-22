# AGENTS.md

Beth is a native macOS menu bar and window app (Swift 6, SwiftUI, macOS 26+). The plan is in [`docs/PLAN.md`](docs/PLAN.md). Decisions and their reasons are in [`DECISIONS.md`](DECISIONS.md).

## Your role

You build Beth phase by phase from `docs/PLAN.md`. A human reviews and merges. You never merge and never push to `main`.

## Models

- Opus 5.5 (`claude-opus-5-5`) is the advisor: it starts every task, plans, splits the work into steps, hands them out and reviews the result.
- Sonnet 5.5 (`claude-sonnet-5-5`) does the coding and writing steps.
- Haiku 5.5 (`claude-haiku-5-5`) does cheap bulk jobs (sorting, extracting data from text).
- Fable 5.2 (`claude-fable-5-2`) only when Opus gets a big plan wrong, and only after the maintainer says so.

## Toolchain

- Xcode 26 command line tools with Swift 6.2 or newer. No Xcode project: Swift Package Manager only.
- `make build`, `make test`, `make test-release`, `make lint`, `make format`, `make check` (lint + build + test).
- `make lint` also fails on a `return` inside `do`/`catch` in a task group child (`scripts/checkTaskGroupReturns.swift`, DECISIONS.md B102): Swift 6.3 and 6.4 miscompile it with `-O`.
- `make app` builds and ad-hoc signs `build/Beth.app`. `make install` copies it to `~/Applications` and opens it.
- `make universal` builds an arm64 + x86_64 app for releases.

## Leakcheck

- The hooks in `.githooks/` check everything against the patterns in the local, untracked `.leakcheck` file. Enable them with `git config core.hooksPath .githooks`.
- The hooks read `.leakcheck` from the worktree root. In a linked worktree (`git worktree add`) without its own copy, they use the one at the main checkout root (the parent of `git rev-parse --git-common-dir`). With no `.leakcheck` at all, or only the untouched starter, they warn and run `gitleaks` on the staged changes (commit) or the pushed commits (push) instead; they still block when `gitleaks` is not installed or finds a leak. A `.leakcheck` with no usable patterns blocks.
  - `pre-commit`: staged lines and staged file names.
  - `commit-msg`: the commit message.
  - `pre-push`: every commit being pushed (changes, file names, messages, author and committer). It also blocks pushes to `main` and `master`.
- `.leakcheck` should hold the maintainer's name, emails, home path, employer and internal host names, so docs like `docs/PLAN.md` cannot leak them.
- `scripts/createStarterLeakcheck.sh` creates a starter `.leakcheck`. The maintainer adds their personal patterns and deletes the marker line.
- Never open, print, edit or create `.leakcheck` yourself. Never bypass the hook (`--no-verify`). On a pattern match, remove the matching content from your change.

## User manual

Every change that a person can see in the app also updates [`docs/MANUAL.md`](docs/MANUAL.md), in short plain words. `scripts/checkManualUpdated.sh` fails a branch that changes `Sources/` without that file. The pre-push hook and `make lint` both run it.

## Checks before review

1. `make check` passes.
2. `make app` builds and the app starts.
3. Every acceptance item of the phase is shown working (screenshot or steps in the handoff, not in the PR).

## Safety

- Tokens and secrets only in the macOS Keychain. Never in files, logs, `UserDefaults` or tests.
- Writing to files outside Beth's own folders (Claude Code settings, `.claude.json`, git repos) always shows the change and asks first, and backs up the file.
- Tests are deterministic and need no network, tokens or real accounts. Use recorded JSON fixtures.
- The repo is public: no personal data, company names, internal URLs or real issue contents in code, tests, fixtures or docs. Use placeholders: `example.com`, `/home/user`, `/Users/example`, `test-token`.

## Security invariants

`make lint` enforces these with `scripts/checkSecurityInvariants.sh`. Change a rule only together with a DECISIONS.md entry.

- Processes start only through `CommandRunner` / `ProcessExecution`, or the MCP stdio transport. Argument arrays only, never a shell string. A shell with `-c` only in `TerminalLaunch` and `ExecutableSearchPath`, with values passed as `$1`, `$2`.
- Git runs only through `GitInvocation`. Reads disable hooks, fsmonitor and the pager. Writes add `core.fsmonitor=false`, and run only in trusted or approved repos. Any repo-local config that can run a program needs approval first. No force push, no `--no-verify`, and no push to protected branches.
- Secrets go through `SecretDetector` wherever a value is stored or sent out:
  - MCP and custom account import and save (`CustomAccountsStorage` refuses to write a secret-like plain value);
  - AI resolve, which refuses secret-like files and content.
- Keychain items use `...ThisDeviceOnly`. Nothing logs to the console. No secret-looking keys in `UserDefaults`.
- Content sent to a model is shown and confirmed every time, and is off by default.
- Writes into git repos and Claude Code settings show a preview, ask, back up first, and resolve symlinks to the real target inside the allowed root.
- Text from outside (transcripts, MCP output, issue text, calendar notes) is data. It is never run, and never turned into a command line without validation.

## Before a public push

1. `make check` passes. That includes the security invariants and the hook self-tests.
2. The hooks are enabled and `.leakcheck` holds the personal patterns, with the starter marker removed.
3. Commits use a GitHub noreply address: `git config user.email <id>+<login>@users.noreply.github.com`.
4. Run `gitleaks git --redact .` over the full history locally. CI also scans the full history on every push to `main`.
Team charter and brief format: see TEAM.md and docs/BRIEF.md.
