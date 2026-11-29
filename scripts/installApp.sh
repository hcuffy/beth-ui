#!/bin/sh
set -eu

repositoryRoot=$(cd "$(dirname "$0")/.." && pwd -P)
installDirectory="${INSTALL_DIRECTORY:-$HOME/Applications}"
sourceBundle="$repositoryRoot/build/Beth.app"
targetBundle="$installDirectory/Beth.app"

if [ ! -d "$sourceBundle" ]; then
  sh "$repositoryRoot/scripts/buildApp.sh"
fi

if pgrep -x Beth > /dev/null 2>&1; then
  osascript -e 'tell application id "io.github.hcuffy.beth" to quit' > /dev/null 2>&1 || pkill -x Beth || true
  sleep 1
fi

mkdir -p "$installDirectory"
rm -rf "$targetBundle"
ditto "$sourceBundle" "$targetBundle"
echo "Installed $targetBundle"

if [ "${OPEN_AFTER_INSTALL:-1}" = "1" ]; then
  open "$targetBundle"
fi
