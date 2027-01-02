# Beth

Beth is a personal productivity companion for your Mac, in the menu bar and in a full window. It keeps your working day in one place: which Claude Code agents work or wait for you, what is assigned to you, unread messages, your next meeting and your running timer. It is built for one person's own Mac, not for a team.

Everything Beth connects to is optional. It shows only what you have set up, and each section appears once its service is connected. It is written in Swift and SwiftUI. Secrets stay in the macOS Keychain, and nothing leaves your Mac unless you confirm it.

Status: early development, shipped as betas. What works today:

- Claude Code sessions across all config folders, with notifications when one works, waits for you or needs permission, plus optional hooks and herdr support
- An Inbox that ranks everything that needs you, with done and snooze
- Projects and branches in your projects folder, quick git actions and a three-way conflict resolver, with optional AI resolve
- A built-in terminal with tabs, and a `beth` command for any terminal
- A command palette (⌘K), push-to-talk voice input and a global hotkey
- Tasks from GitHub, GitLab and Linear, with labels, sorting, editing and a Start task flow that creates a branch and opens Claude
- Unread Slack direct messages and mentions, marked read in Slack when you open them, and an optional Focus auto-reply that answers new direct messages while you focus, in your own words and with the pronoun you pick, and a Vacation Mode that answers direct messages and mentions with your away note and an optional return date
- Meeting reminders from the calendars in macOS Calendar, with one-click join
- A time tracker timer through a local MCP server (TMetric today)
- Any MCP server, added by hand or discovered in Claude Code, Cursor and Claude Desktop configs, with tools in the palette, pinned widgets and login for remote servers (OAuth)
- Claude Code plugins and skills, productivity insights with local Privacy Guard masking, and a remote connector that lets a remote MCP client read a summary of your day
- Voice replies to agents, a full uninstall, and a menu bar icon that follows your menu bar color until something needs you
- Crash resilience: Safe Mode after two failed starts in a row, macOS crash reports and system diagnostics in Settings → Diagnostics, every background check supervised on its own so one failing part is paused with a Resume button instead of taking Beth down, and the T3 Code insights read in a separate helper process

Planned: more connector tools, a list of Linear issues that are ready for you, and a signed and notarized download. See [`docs/PLAN.md`](docs/PLAN.md).

See the [user manual](docs/MANUAL.md) for how to use what works today.

## Requirements

- macOS 26 or newer
- To build from source: Xcode 26 command line tools (Swift 6.2 or newer), installed with `xcode-select --install`

## Install a release

1. Download `Beth-<version>.dmg` from the [GitHub Releases](https://github.com/hcuffy/beth-ui/releases) page. Betas are listed as prereleases and named `Beth-<version>-beta.<number>.dmg`. Each release also has a matching `.dmg.sha256` file. To check the download, run `shasum -a 256 -c Beth-<version>.dmg.sha256` in the download folder.
2. Open the disk image and drag Beth to Applications.
3. Releases are not signed by Apple yet, so macOS blocks the first start. Right-click Beth in Applications, choose Open, then Open again. On recent macOS, you may instead need System Settings, Privacy & Security, "Open Anyway".
4. After the first install Beth checks for new versions itself and can install them. Choose the Stable or Beta channel in Settings → General → Updates.
5. If macOS still says the app is damaged or cannot be opened, remove the download quarantine flag: `xattr -dr com.apple.quarantine /Applications/Beth.app`. Only do this for a disk image you downloaded from the Releases page above.

## Build from source

```sh
git config core.hooksPath .githooks
sh scripts/createStarterLeakcheck.sh
make install
```

`make install` builds `build/Beth.app`, copies it to `~/Applications` and opens it. Beth appears in the menu bar.

The first two commands are for contributors: they turn on the git hooks that check every commit and push for personal data. The hooks read a local, untracked `.leakcheck` file at the root of the checkout. Linked git worktrees without their own `.leakcheck` use the one in the main checkout. Without a `.leakcheck`, or with the untouched starter, the hooks warn and run [gitleaks](https://github.com/gitleaks/gitleaks) instead (install it with `brew install gitleaks`); they block when it is missing or finds a secret. See [CONTRIBUTING.md](CONTRIBUTING.md). To only run the app, `make install` is enough.

Optional, recommended: run `sh scripts/createDevSigningIdentity.sh` once. It creates a local "Beth Dev" code signing certificate (macOS asks for your password to trust it). Builds then sign with it instead of ad hoc, so macOS keeps calendar and Keychain permissions across rebuilds.

| Command          | What it does                                                                                                   |
| ---------------- | -------------------------------------------------------------------------------------------------------------- |
| `make build`     | Debug build                                                                                                    |
| `make test`      | Run tests                                                                                                      |
| `make lint`      | Format check, no-comments, parameter-count and task group return checks, script and workflow checks, manual check, security invariants |
| `make format`    | Apply `swift format` to the sources, tests and scripts                                                         |
| `make check`     | Lint, build and test                                                                                           |
| `make app`       | Build and sign `build/Beth.app`                                                                                |
| `make universal` | Build an arm64 + x86_64 app for releases                                                                       |
| `make dmg`       | Build a universal app and pack `dist/Beth-<version>.dmg`                                                       |
| `make install`   | Build, install to `~/Applications`, open                                                                       |
| `make icon`      | Regenerate the app icon                                                                                        |
| `make clean`     | Remove `.build`, `build` and `dist`                                                                            |

## The `beth` command

`Beth.app` contains a `beth` command that talks to the running app over a local socket. Terminal tabs inside Beth have it on `PATH`. To use it elsewhere, open Settings, General, "Install `beth` command…". It asks first, then links `~/.local/bin/beth` to the app.

```sh
beth agents            # running agents
beth tasks             # your tasks
beth start <ID>        # open the Start task sheet in Beth
beth jump <name>       # jump to an agent
beth timer [start <ID> | stop]
beth slack             # unread messages
beth open <project>    # terminal in a project
```

Exit code 0 is done, 1 an error, 2 Beth is not running. ⌘K in Beth opens the command palette.

## Release signing and notarization

Local builds are signed ad hoc with the hardened runtime. Public releases need a Developer ID signature and notarization. You need an Apple Developer account, a "Developer ID Application" certificate in your keychain and an app-specific password.

1. Store the notarization credentials once: `xcrun notarytool store-credentials beth-notary --apple-id <apple id> --team-id <team id> --password <app-specific password>`.
2. Build and sign: `SIGNING_IDENTITY="Developer ID Application: <name> (<team id>)" make universal`. The script signs with `--timestamp --options runtime`.
3. Zip the app: `ditto -c -k --keepParent build/Beth.app build/Beth.zip`.
4. Submit and wait: `xcrun notarytool submit build/Beth.zip --keychain-profile beth-notary --wait`. On failure read the log with `xcrun notarytool log <submission id> --keychain-profile beth-notary`.
5. Staple the ticket: `xcrun stapler staple build/Beth.app`.
6. Check: `codesign -dv --verbose=4 build/Beth.app` shows `flags=0x10000(runtime)`, and `spctl --assess --type execute --verbose build/Beth.app` says `accepted`.
7. Zip the stapled app again for distribution, or make a disk image: `SKIP_BUILD=1 make dmg` packs the stapled `build/Beth.app` into `dist/Beth-<version>.dmg` (a plain `make dmg` builds a universal app first). Sign the disk image itself and notarize it too if you share it outside your team.

### Release workflow

`.github/workflows/release.yml` publishes releases from commits on `main`. Push a tag `v<version>` that matches `VERSION` (for example `v0.1.0`), or a beta tag `v<version>-beta.<number>` (for example `v0.1.0-beta.1`). The workflow runs `make dmg`, writes `Beth-<tag without v>.dmg.sha256` and attaches both files to a GitHub Release. A beta tag publishes a prerelease. It fails when the tag does not match `VERSION`. Run it by hand (`workflow_dispatch`) for a dry run: it builds the same files and uploads them as a workflow artifact, without a release.

When the repository secrets `MACOS_CERT_P12_BASE64`, `MACOS_CERT_PASSWORD`, `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID` and `NOTARY_PASSWORD` are all set, the workflow signs the app with the Developer ID certificate, then signs, notarizes and staples the disk image. Without them a `v<version>` tag fails, while a beta tag and a dry run ship an ad hoc signed image.

### In-app updates

Beth reads the GitHub Releases list, picks the newest release for the chosen channel (Stable skips prereleases, Beta takes any), downloads `Beth-<version>.dmg` and installs it only if it matches `Beth-<version>.dmg.sig`. The signature is an Ed25519 signature of the disk image, so it does not depend on Apple signing. The public key is in `Resources/UpdatePublicKey.txt` and is written into the app by `scripts/buildApp.sh` (key `BethUpdatePublicKey`). The release label (for example `0.1.0-beta.5`) is written as `BethReleaseLabel` from `RELEASE_LABEL`, because `VERSION` does not change between betas.

One-time setup by the maintainer:

1. `swift scripts/updateSigning.swift generate` prints a public and a private key. Keep the private key out of the repository and out of chat.
2. Put the public key into `Resources/UpdatePublicKey.txt` and commit it.
3. Add the private key as the repository secret `UPDATE_SIGNING_KEY`, or as a secret of the `release` environment. The release workflow then signs every disk image after notarization, checks the signature against the public key and attaches `Beth-<version>.dmg.sig`.

Every release tag, beta included, fails without `UPDATE_SIGNING_KEY`; only dry runs may go without. With a repository secret, CI on `main` and on pull requests from this repository (not forks or Dependabot) also checks that the private key matches the committed public key. Automatic download and install is on by default; a saved choice is kept. Without the public key a build can check for updates but opens the release page instead of installing. Releases without a `.sig` file behave the same way. Losing the private key means installed apps cannot trust new releases: ship the new public key in a release that people install by hand.

## Uninstall

Open Settings → General and click Uninstall…. Beth lists everything it added to this Mac (its data folder, caches, settings, saved window state, launch at login, the `beth` command link, its hooks in Claude Code settings, privacy permissions and the local "Beth Dev" signing certificate), each with a checkbox. It removes the checked items, moves itself to the Trash and quits. It keeps your tokens in the Keychain (service `io.github.hcuffy.beth`, one item named `beth.vault`), every `.beth-backup-` copy and your shell profile: if you added Beth's folder to `PATH` in `~/.zprofile`, remove that line yourself. See [docs/MANUAL.md](docs/MANUAL.md#uninstall).

To remove it by hand instead: quit Beth from its menu, then delete `~/Applications/Beth.app`.

## License

Apache License 2.0. See [LICENSE](LICENSE).
