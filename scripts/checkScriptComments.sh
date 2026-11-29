#!/bin/sh
set -eu

status=0
for file in "$@"; do
  [ -f "$file" ] || continue
  findings=$(awk '
    NR == 1 && /^#!/ { next }
    heredoc != "" {
      line = $0
      sub(/^[\t]+/, "", line)
      if (line == heredoc) { heredoc = "" }
      next
    }
    /^[ \t]*#/ { printf "%s:%d: full-line comment\n", FILENAME, NR }
    {
      if (match($0, /<<-?[ \t]*["'"'"']?[A-Za-z_][A-Za-z0-9_]*["'"'"']?[ \t]*$/)) {
        marker = substr($0, RSTART, RLENGTH)
        gsub(/[<\-"'"'"' \t]/, "", marker)
        heredoc = marker
      }
    }
  ' "$file")
  if [ -n "$findings" ]; then
    printf '%s\n' "$findings"
    status=1
  fi
done
if [ "$status" -ne 0 ]; then
  echo "Comments are not allowed (CONTRIBUTING.md). Put the reason in DECISIONS.md or scripts/README.md."
fi
exit "$status"
