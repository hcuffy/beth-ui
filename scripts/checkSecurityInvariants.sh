#!/bin/sh
set -u

repositoryRoot=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repositoryRoot" || exit 1
failures=0

report() {
  echo "security: $1"
  failures=$((failures + 1))
}

onlyIn() {
  rule=$1
  pattern=$2
  allowed=$3
  matches=$(grep -rlE -e "$pattern" Sources 2>/dev/null | sort)
  for file in $matches; do
    case " $allowed " in
      *" $file "*) ;;
      *) report "$file: $rule" ;;
    esac
  done
}

forbidden() {
  rule=$1
  pattern=$2
  shift 2
  matches=$(grep -rnE -e "$pattern" "$@" 2>/dev/null)
  if [ -n "$matches" ]; then
    printf '%s\n' "$matches" | cut -d: -f1,2 | while IFS= read -r location; do echo "security: $location: $rule"; done
    failures=$((failures + 1))
  fi
}

onlyIn "starts a process outside the reviewed runners (use CommandRunner)" 'Process\(\)' \
  "Sources/Beth/ProjectActionsView.swift Sources/BethCore/CustomAccounts/McpStdioTransport.swift Sources/BethCore/ProcessExecution.swift"
onlyIn "runs a shell with -c outside the reviewed launchers" '"-l", "-c"|"-i", "-c"|"/bin/(ba|z)?sh", *"-c"' \
  "Sources/BethCore/TerminalLaunch.swift Sources/BethCore/CustomAccounts/ExecutableSearchPath.swift"
onlyIn "names the git executable outside GitInvocation" '"/usr/bin/git"|executable: *"git"' "Sources/BethCore/GitInvocation.swift"
forbidden "logs to the console; secrets could end up in logs" '(^|[^A-Za-z.])print\(|NSLog\(|os_log\(|Logger\(' Sources
forbidden "Keychain item readable after restore to another device (use ...ThisDeviceOnly)" \
  'kSecAttrAccessibleAfterFirstUnlock[^T]|kSecAttrAccessibleAfterFirstUnlock$|kSecAttrAccessibleAlways|kSecAttrAccessibleWhenUnlocked[^T]' Sources
forbidden "stores a secret-looking key in UserDefaults" 'forKey: *"[^"]*([Tt]oken|[Ss]ecret|[Pp]assword|[Aa]pi[Kk]ey)' Sources
forbidden "force push or hook bypass in git arguments" '"--force"|"-f"|"--force-with-lease"|"--no-verify"' Sources
forbidden "plain http URL (https only, localhost is checked at runtime)" '"http://[^l1\[]' Sources
forbidden "binds a server to every interface (the connector listens on 127.0.0.1 only)" 'INADDR_ANY|in6addr_any' Sources
forbidden "absolute home path (repo is public; use /home/user or /Users/example)" '/Users/[A-Za-df-z][A-Za-z]*|/Users/e[a-wyz]|/home/([a-tv-z]|u[a-rt-z])' Sources Tests docs scripts .github README.md AGENTS.md CONTRIBUTING.md DECISIONS.md SECURITY.md
emailHits=$(grep -rnoE -e '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.(com|de|org|net|io|dev|co)' Sources Tests docs scripts README.md AGENTS.md CONTRIBUTING.md DECISIONS.md SECURITY.md 2>/dev/null | grep -vE '@example\.(com|org|net)|noreply@')
if [ -n "$emailHits" ]; then
  printf '%s\n' "$emailHits" | cut -d: -f1,2 | while IFS= read -r location; do echo "security: $location: email address that is not a placeholder (repo is public)"; done
  failures=$((failures + 1))
fi

if [ "$failures" -ne 0 ]; then
  echo "Security invariant check failed. See AGENTS.md, \"Security invariants\"."
  exit 1
fi
echo "Security invariant check passed."
