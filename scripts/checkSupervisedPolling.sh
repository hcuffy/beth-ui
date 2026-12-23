#!/bin/sh
set -u

rootDirectory=${1:-$(cd "$(dirname "$0")/.." && pwd -P)}
cd "$rootDirectory" || exit 1
allowedLoops="Sources/BethCore/Resilience/SupervisedPoller.swift:1 Sources/BethCore/Insights/InsightT3SessionReader.swift:1"
pattern='(^|[^A-Za-z0-9_])while[[:space:](][^{]*Task\.isCancelled'
failures=0

allowedCount() {
  for entry in $allowedLoops; do
    if [ "${entry%:*}" = "$1" ]; then
      echo "${entry##*:}"
      return
    fi
  done
  echo 0
}

files=$(grep -rlE -e "$pattern" Sources --include='*.swift' 2>/dev/null | sort)
for file in $files; do
  matches=$(grep -nE -e "$pattern" "$file")
  count=$(printf '%s\n' "$matches" | wc -l | tr -d ' ')
  [ "$count" -le "$(allowedCount "$file")" ] && continue
  printf '%s\n' "$matches" | cut -d: -f1 | while IFS= read -r line; do
    echo "polling: $file:$line: raw loop on Task.isCancelled (use SupervisedPoller)"
  done
  failures=$((failures + 1))
done

if [ "$failures" -ne 0 ]; then
  echo "Supervised polling check failed. See DECISIONS.md, B105."
  exit 1
fi
echo "Supervised polling check passed."
