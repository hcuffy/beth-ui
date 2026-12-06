# Beth

Beth is my command center on the Mac. I run a lot of Claude Code sessions across a lot of repos, and I was tired of jumping between apps to see which agent needs me, what's on my plate, and when my next meeting is.

Beth shows every agent's status at a glance (working, waiting, blocked or done) and pings me when one needs a reply. It has terminals built in, git quick actions, AI help with merge conflicts, my GitHub, GitLab and Linear tasks, calendar reminders with one-click join, and a TMetric timer. You can plug in any MCP server and run its tools from one palette.

It's native Swift and SwiftUI, and secrets stay in the Keychain. Nothing leaves the Mac unless I say so.

Status: early development. Working today:

- Claude Code sessions across all config folders, with which ones work, wait for you or need permission, and notifications
- Projects and branches in your projects folder, quick git actions and a three-way conflict resolver
- A built-in terminal with tabs
- Meeting reminders from the calendars in macOS Calendar
- Any MCP server, added by hand or discovered in Claude Code, Cursor and Claude Desktop configs, plus the TMetric timer through its MCP server. Remote servers that need a login can be logged in to from the MCP section (OAuth)

Planned: GitLab and Linear tasks, Slack mentions, a command palette and voice commands. See [`docs/PLAN.md`](docs/PLAN.md).

See the [user manual](docs/MANUAL.md) for how to use what works today.

## Requirements

- macOS 26 or newer
- Xcode 26 command line tools (Swift 6.2 or newer): `xcode-select --install`

## Install a release

1. Download `Beth-<version>.dmg` from the [GitHub Releases](https://github.com/hcuffy/beth-ui/releases) page. Betas are listed as prereleases and named `Beth-<version>-beta.<number>.dmg`. Each release also has a matching `.dmg.sha256` file. To check the download, run `shasum -a 256 -c Beth-<version>.dmg.sha256` in the download folder.
2. Open the disk image and drag Beth to Applications.
3. Releases are not signed by Apple yet, so macOS blocks the first start. Right-click Beth in Applications, choose Open, then Open again. On recent macOS, you may instead need System Settings, Privacy & Security, "Open Anyway".
4. If macOS still says the app is damaged or cannot be opened, remove the download quarantine flag: `xattr -dr com.apple.quarantine /Applications/Beth.app`. Only do this for a disk image you downloaded from the Releases page above.

## Build and install

```sh
git config core.hooksPath .githooks
sh scripts/createStarterLeakcheck.sh
make install
```

`make install` builds `build/Beth.app`, copies it to `~/Applications` and opens it. Beth appears in the menu bar.

The leakcheck hooks read `.leakcheck` at the root of the checkout. Linked git worktrees without their own `.leakcheck` use the one in the main checkout.

Optional, recommended: run `sh scripts/createDevSigningIdentity.sh` once. It creates a local "Beth Dev" code signing certificate (macOS asks for your password to trust it). Builds then sign with it instead of ad hoc, so macOS keeps calendar and Keychain permissions across rebuilds.

| Command      | What it does                         |
| ------------ | ------------------------------------ |
| `make build` | Debug build                          |
| `make test`  | Run tests                            |
| `make lint`  | Format check and no-comments check   |
| `make check` | Lint, build and test                 |
| `make app`   | Build and sign `build/Beth.app`      |
| `make install` | Build, install to `~/Applications`, open |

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

## Uninstall

Open Settings → General and click Uninstall…. Beth lists everything it added to this Mac (its data folder, caches, settings, saved window state, launch at login, the `beth` command link, its hooks in Claude Code settings, privacy permissions and the local "Beth Dev" signing certificate), each with a checkbox. It removes the checked items, moves itself to the Trash and quits. It keeps your tokens in the Keychain (service `io.github.hcuffy.beth`), every `.beth-backup-` copy and your shell profile: if you added Beth's folder to `PATH` in `~/.zprofile`, remove that line yourself. See [docs/MANUAL.md](docs/MANUAL.md#uninstall).

To remove it by hand instead: quit Beth from its menu, then delete `~/Applications/Beth.app`.

## License

Apache License 2.0. See [LICENSE](LICENSE).
