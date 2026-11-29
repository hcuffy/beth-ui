# Manual checks

Results of checks done by hand in the built app (`make app`). Update the date when a check is repeated.

## HEN-380: `beth agents` against `herdr agent list` (2026-11-25)

- Both ran against the same machine with one herdr pane running Claude Code and one more Claude Code session started outside herdr.
- `herdr agent list` returned the one agent in its own pane.
- `beth agents` returned that same agent (matched by pane id) plus the session that runs outside herdr.
- Result: `beth agents` is a superset of `herdr agent list`. Every herdr agent appears in Beth; the extra rows come from Claude Code hook events, which herdr does not see. Status wording differs: herdr `idle` shows as "Waiting for your reply" in Beth.
- The first call right after launch said "Beth is not running" for a few seconds, until the socket accepted connections.
