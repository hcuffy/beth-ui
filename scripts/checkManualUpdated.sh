#!/bin/sh
set -eu

baseRef=${1-}
headRef=${2:-HEAD}

if [ -z "$baseRef" ]; then
  if git rev-parse --verify -q origin/main >/dev/null; then
    baseRef=origin/main
  elif git rev-parse --verify -q origin/master >/dev/null; then
    baseRef=origin/master
  elif git rev-parse --verify -q main >/dev/null; then
    baseRef=main
  else
    echo "checkManualUpdated: could not find origin/main or main to compare against." >&2
    exit 1
  fi
fi

if ! git rev-parse --verify -q "$baseRef^{commit}" >/dev/null; then
  echo "checkManualUpdated: cannot resolve $baseRef." >&2
  exit 1
fi

if ! git rev-parse --verify -q "$headRef^{commit}" >/dev/null; then
  echo "checkManualUpdated: cannot resolve $headRef." >&2
  exit 1
fi

if [ "$(git rev-parse "$baseRef^{commit}")" = "$(git rev-parse "$headRef^{commit}")" ]; then
  exit 0
fi

sourceChanged=0
manualChanged=0
while IFS= read -r path; do
  [ -z "$path" ] && continue
  case "$path" in
    Sources/*)
      sourceChanged=1
      ;;
    docs/MANUAL.md)
      manualChanged=1
      ;;
  esac
done <<CHANGED
$(git diff --name-only "$baseRef...$headRef")
CHANGED

if [ "$sourceChanged" -eq 1 ] && [ "$manualChanged" -eq 0 ]; then
  echo "checkManualUpdated: this branch changes files under Sources/ but does not update docs/MANUAL.md. Describe the change in plain words in the manual." >&2
  exit 1
fi
