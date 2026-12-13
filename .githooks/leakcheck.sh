#!/bin/sh

leakcheckLoad() {
  repositoryRoot=$(git rev-parse --show-toplevel) || exit 1
  commonGitDirectory=$(git rev-parse --path-format=absolute --git-common-dir) || exit 1
  mainCheckoutRoot=$(dirname "$commonGitDirectory")
  patternFile="$repositoryRoot/.leakcheck"
  if [ ! -f "$patternFile" ]; then
    patternFile="$mainCheckoutRoot/.leakcheck"
  fi
  leakcheckFallback=none
  if [ ! -f "$patternFile" ]; then
    echo "leakcheck: missing .leakcheck at the worktree root and at the main checkout root — personal-pattern check skipped; gitleaks runs instead." >&2
    leakcheckFallback=missing
    leakcheckMatchFound=0
    return 0
  fi
  patternLines=$(tr -d '\r' < "$patternFile")
  starterMarker="# leakcheck-starter: delete this line after adding personal patterns"
  if printf '%s\n' "$patternLines" | grep -qxF -e "$starterMarker"; then
    echo "leakcheck: .leakcheck is still the starter file — personal patterns not added yet; its generic patterns still run, plus gitleaks." >&2
    leakcheckFallback=starter
  fi
  usablePatternCount=$(printf '%s\n' "$patternLines" | grep -cv -e '^[[:space:]]*$' -e '^[[:space:]]*#')
  if [ "$usablePatternCount" -eq 0 ]; then
    echo "leakcheck: .leakcheck has no usable patterns; $leakcheckAction blocked." >&2
    exit 1
  fi
  leakcheckMatchFound=0
}

leakcheckRunGitleaks() {
  if ! command -v gitleaks >/dev/null 2>&1; then
    echo "leakcheck: gitleaks not installed; $leakcheckAction blocked (fail closed)." >&2
    return 1
  fi
  if [ "$leakcheckAction" = "push" ]; then
    [ -z "$leakcheckPushRange" ] && return 0
    printf '%s\n' "$leakcheckPushRange" | while IFS= read -r pushedRange; do
      [ -z "$pushedRange" ] && continue
      gitleaks git --redact --no-banner --exit-code=1 --log-opts="$pushedRange" . || exit 1
    done || return 1
  else
    gitleaks git --staged --redact --no-banner --exit-code=1 . || return 1
    if [ -n "$leakcheckMessageFile" ]; then
      grep -v '^#' "$leakcheckMessageFile" | gitleaks stdin --redact --no-banner --exit-code=1 || return 1
    fi
  fi
  return 0
}

leakcheckScan() {
  scanLabel=$1
  scanText=$2
  [ "$leakcheckFallback" = "missing" ] && return 0
  [ -z "$scanText" ] && return 0
  lineNumber=0
  while IFS= read -r pattern <&4 || [ -n "$pattern" ]; do
    lineNumber=$((lineNumber + 1))
    if printf '%s\n' "$pattern" | grep -q -e '^[[:space:]]*$' -e '^[[:space:]]*#'; then
      continue
    fi
    printf '%s\n' "$scanText" | grep -Eq -e "$pattern" 2>/dev/null
    grepStatus=$?
    if [ "$grepStatus" -eq 0 ]; then
      echo "leakcheck: $scanLabel matches pattern on line $lineNumber of .leakcheck" >&2
      leakcheckMatchFound=1
    elif [ "$grepStatus" -ne 1 ]; then
      echo "leakcheck: invalid pattern on line $lineNumber; $leakcheckAction blocked" >&2
      exit 1
    fi
  done 4<<PATTERNS
$patternLines
PATTERNS
}

leakcheckFinish() {
  if [ "$leakcheckFallback" != "none" ]; then
    leakcheckRunGitleaks || exit 1
  fi
  if [ "$leakcheckMatchFound" -ne 0 ]; then
    echo "leakcheck: $leakcheckAction blocked. Remove the matching content and try again." >&2
    exit 1
  fi
  exit 0
}
