#!/bin/sh

expectedRoot=$(cd "$(dirname "$0")/.." && pwd -P) || exit 0
repositoryRoot=$(git -C "$expectedRoot" rev-parse --show-toplevel 2>/dev/null) || exit 0
repositoryRoot=$(cd "$repositoryRoot" && pwd -P) || exit 0
if [ "$repositoryRoot" != "$expectedRoot" ]; then
  exit 0
fi
patternFile="$repositoryRoot/.leakcheck"

if [ -e "$patternFile" ] || [ -L "$patternFile" ]; then
  exit 0
fi

if (
  umask 077
  set -C
  cat > "$patternFile" <<'PATTERNS'
# Local only and gitignored: never commit this file or paste its patterns anywhere.
# One extended regex (grep -E) per line; blank lines and lines starting with # are skipped.
# Add your own personal patterns below the generic ones: emails, full name, home path.
# leakcheck-starter: delete this line after adding personal patterns
# Until that marker line is deleted, the pre-commit hook blocks every commit.

# GitHub tokens
ghp_[A-Za-z0-9]{36}
github_pat_[A-Za-z0-9_]{22,}
gho_[A-Za-z0-9]{36}
# Private key header
-----BEGIN [A-Z ]*PRIVATE KEY-----
# AWS access key id
AKIA[0-9A-Z]{16}
# Stripe live secret key
sk_live_[0-9A-Za-z]{10,}
# Slack tokens
xox[baprs]-[0-9A-Za-z-]{10,}
# GitHub app, user-to-server, refresh tokens
gh[usr]_[A-Za-z0-9]{36}
# GitLab tokens
glpat-[A-Za-z0-9_-]{20,}
gl(oas|ptt|rt|dt|ft|cbt|imt|agent)-[A-Za-z0-9_-]{20,}
# Linear API key
lin_api_[A-Za-z0-9]{40}
lin_oauth_[A-Za-z0-9]{40,}
# Slack app-level token and webhook
xapp-[0-9]-[A-Za-z0-9-]{10,}
hooks\.slack\.com/services/T[A-Za-z0-9]+/B[A-Za-z0-9]+/[A-Za-z0-9]+
# Anthropic API key
sk-ant-[A-Za-z0-9_-]{20,}
# OpenAI API key
sk-(proj|svcacct|admin)-[A-Za-z0-9_-]{20,}
# xAI API key
xai-[A-Za-z0-9]{40,}
# Google API key and OAuth access token
AIza[0-9A-Za-z_-]{35}
ya29\.[0-9A-Za-z_-]{20,}
# npm token
npm_[A-Za-z0-9]{36}
# Stripe restricted and test keys
(rk|sk)_(live|test)_[0-9A-Za-z]{10,}
PATTERNS
) 2>/dev/null; then
  echo "prepare: created starter .leakcheck; add your personal patterns"
fi
exit 0
