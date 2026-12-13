# Contributing

Short rules for every change to this repo. Setup and commands: [README.md](README.md). Agent guide: [AGENTS.md](AGENTS.md).

## Branches and pull requests

- Branch from `main`. The branch name contains the issue id, e.g. `beth-12-menu-bar-panel`.
- Open a pull request to `main`. The body is short and contains `Fixes <issue id>`.
- One deliverable per pull request.
- The maintainer reviews and merges. Never push directly to `main` and never merge your own pull request.
- To update a branch, merge `main` into it. Do not rebase or force-push.

## Commits

- Subjects are imperative and sentence case, with no prefix (no Conventional Commits) and identifiers in backticks, e.g. ``Add `MenuBarPanel` ``.
- Never use `git commit --no-verify`. The leakcheck pre-commit hook must pass. Without a local `.leakcheck` (or with the untouched starter) it warns and runs `gitleaks` on the staged changes; install it with `brew install gitleaks`. The hook blocks when `gitleaks` is missing or finds a secret.

## Dependencies

- Swift packages are pinned in `Package.resolved`. New dependencies use the newest release older than 14 days.
- Each new dependency gets a DECISIONS.md entry saying why it is needed.

## Conventions

- Swift 6 strict concurrency, SwiftUI first, AppKit only where SwiftUI cannot do it.
- `swift format` with `.swift-format` (4 spaces, line length 150). `make lint` must pass.
- User-facing changes update [`docs/MANUAL.md`](docs/MANUAL.md) in plain words. `make lint` and the pre-push hook check this.
- No code comments or doc comments (lint error: `scripts/checkNoComments.swift`). Only directives stay: `// swift-tools-version`, `// swift-format-ignore`, shebangs. Rationale goes in DECISIONS.md.
- At most 250 lines per file and at most 3 parameters per function (pass a struct instead).
- Full names, no abbreviations (`button`, not `btn`). Allowed short names: `id`, `url`, `api`, `mcp`. Caught errors are named `error`.
- Names: lowerCamelCase for functions, properties and variables; UpperCamelCase for types, protocols and enums.
- No force unwrap (`!`), no `try!`, no implicitly unwrapped optionals.
- Keep a type in the file that uses it; shared types of a folder go in that folder's `Types.swift`.
- Tests use Swift Testing (`import Testing`) in `Tests/<Target>Tests/`, named `<Subject><Scenario>Tests.swift`.

## Swift practices

Baseline: the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/). Points marked (lint) fail `make lint`; the rest are checked in review.

Safety
- No force unwrap (`!`), `try!`, `as!` or implicitly unwrapped optionals outside tests (lint). Use `if let`, `guard let`, `??` or `throws`.
- Exit early with `guard` so the main path stays unindented (lint: `UseEarlyExits`).
- `let` by default; `var` only when the value changes.
- Tightest access first: `private`, then `fileprivate`, `internal`, `public` only for what `Beth` uses from `BethCore`.

Types and design
- Structs and enums first. Classes only for shared identity or reference behaviour (stores, AppKit bridges), and always `final`.
- Model state with enums and associated values so impossible states cannot be written.
- Protocols and composition over inheritance; inject protocols (`CommandRunner`, `SecretStore`) so tests use fakes.
- Let the compiler synthesise `Codable`, `Equatable`, `Hashable`, `Sendable`.

Naming
- Clear at the call site (`remove(at: index)`), argument labels that read as a phrase.
- UpperCamelCase types, lowerCamelCase everything else (lint). Booleans read as statements: `isScanning`, `hasToken`, `needsAttention`.

Concurrency (Swift 6 language mode, strict checking on)
- `async`/`await` and structured concurrency (`async let`, `TaskGroup`); no new completion-handler APIs.
- UI and stores on `@MainActor`; shared mutable state in actors.
- Types crossing isolation are `Sendable`. Compiler concurrency warnings are bugs: fix, don't silence.

Memory
- `[weak self]` in long-lived closures (timers, FSEvents callbacks, notification observers, process handlers).
- Delegates are `weak`.

Errors
- Throw typed, meaningful errors (`throws(SecretStoreError)` where the set is closed) instead of returning `nil` for failure.

SwiftUI
- Small views; `@State` for view-local state, `@Observable` models (never `ObservableObject`/`@Published`).
- No business logic in views: it lives in `BethCore` and is unit tested.

Tooling and testing
- Swift Package Manager only; `swift-format` with `.swift-format` is the one style.
- Swift Testing (`@Test`, `#expect`) for all tests.
- Measure with Instruments (Time Profiler, Allocations, Energy Log) before optimising.
