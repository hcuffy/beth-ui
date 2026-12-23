# Scripts

| Script | What it does |
| --- | --- |
| `buildApp.sh` | Builds and assembles `build/Beth.app` puts the `beth` command in `Contents/Helpers`, and signs both with the hardened runtime. It uses `SIGNING_IDENTITY` if set, then a local "Beth Dev" identity if one exists, and otherwise signs ad hoc. `UNIVERSAL=1` builds arm64 and x86_64 with `--build-system swiftbuild`. `SKIP_COMPILE=1` reuses the last build and only assembles and signs. `RELEASE_LABEL` sets the version shown to the updater (default `VERSION`); `UPDATE_PUBLIC_KEY` overrides `Resources/UpdatePublicKey.txt`. |
| `makeDmg.sh` | Builds a universal app (skip with `SKIP_BUILD=1`) and packs it with an Applications link into `dist/Beth-<version>.dmg`, then prints the SHA-256. It does not sign or notarize the disk image. |
| `installApp.sh` | Quits a running Beth, copies the app to `~/Applications` and opens it. |
| `createDevSigningIdentity.sh` | Creates a self-signed "Beth Dev" code signing certificate in the login keychain and trusts it for code signing, so local builds keep macOS permissions. |
| `createStarterLeakcheck.sh` | Creates a starter `.leakcheck` (mode 600) when it is missing and the checkout is the git root. It never reads or overwrites an existing one. Until the marker line is deleted, the hooks also run `gitleaks`. |
| `checkParameterCount.swift` | Fails on `func` declarations in `Sources` with more than 3 parameters (system delegate requirements such as `urlSession` excepted). Initializers and tests are not checked. |
| `checkTaskGroupReturns.swift` | Fails when a task group child closure (`addTask` and its variants, including closures nested in it) has a `return` inside a `do` or `catch` block. Swift 6.3 and 6.4 miscompile that shape with `-O` (DECISIONS.md B101/B102). |
| `checkTaskGroupReturns.test.sh` | Self-test for the task group return check, using temporary fixtures. |
| `checkSupervisedPolling.sh` | Fails when a Swift file in `Sources` has a `while` loop on `Task.isCancelled` (a hand-written polling loop; use `SupervisedPoller`). Two files are allowed one such loop each: `SupervisedPoller.swift` and `InsightT3SessionReader.swift` (DECISIONS.md B105). |
| `checkSupervisedPolling.test.sh` | Self-test for the supervised polling check, using temporary fixtures. |
| `checkNoComments.swift` | Fails on comments in Swift files (directives excepted) and on files over 250 lines. |
| `checkScriptComments.sh` | Fails on full-line comments in shell scripts, hooks, workflows and the Makefile. It skips shebangs and heredoc bodies. |
| `checkSecurityInvariants.sh` | Enforces the rules in AGENTS.md, "Security invariants". |
| `checkWorkflowPins.sh` | Fails if a workflow uses a third-party action not pinned to a full commit SHA with a version comment, or has no top-level `permissions:`. |
| `checkWorkflowPins.test.sh` | Self-test for the pin check, using temporary fixtures. |
| `printTestCrashReport.sh` | Read-only. Prints the newest `swiftpm-testing-helper` or `BethPackageTests` crash report from the DiagnosticReports folders: exception, abort message, crashed-thread backtrace and last exception backtrace. CI runs it when the Test step fails. |
| `checkManualUpdated.sh` | Fails if the branch changes `Sources/` against `origin/main` (or `main`) and does not also update `docs/MANUAL.md`. |
| `checkGitHooks.test.sh` | Self-test for the git hooks in a temporary repo: content, file names, commit messages, the push range, blocking pushes to `main`, and the starter marker. |
| `updateSigning.swift` | Makes the Ed25519 key pair for in-app updates (`generate`), prints the public key (`public`), signs a disk image into `<file>.sig` (`sign`, private key from `UPDATE_SIGNING_KEY`) and checks a signature (`verify`). |
| `makeIcon.swift`, `makeIcon.sh` | Draw the app icon in Core Graphics and build `Resources/AppIcon.icns`. |
