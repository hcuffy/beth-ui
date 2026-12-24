#!/bin/sh
set -eu

repositoryRoot=$(cd "$(dirname "$0")/.." && pwd -P)
installDirectory="${INSTALL_DIRECTORY:-$HOME/Applications}"
sourceBundle="$repositoryRoot/build/Beth.app"
targetBundle="$installDirectory/Beth.app"

if [ ! -d "$sourceBundle" ]; then
  sh "$repositoryRoot/scripts/buildApp.sh"
fi

isBethRunning() {
  pgrepStatus=0
  pgrep -U "$(id -u)" -x Beth > /dev/null 2>&1 || pgrepStatus=$?
  case "$pgrepStatus" in
    0) return 0 ;;
    1) return 1 ;;
  esac
  echo "pgrep failed with status $pgrepStatus, so nothing was installed." >&2
  exit 1
}

if isBethRunning; then
  osascript -e 'tell application id "io.github.hcuffy.beth" to quit' > /dev/null 2>&1 || pkill -U "$(id -u)" -x Beth || true
  quitChecks=$(( ${QUIT_TIMEOUT_SECONDS:-10} * 10 ))
  while isBethRunning; do
    if [ "$quitChecks" -le 0 ]; then
      echo "Beth is still running, so nothing was installed. Quit Beth, then run this again." >&2
      exit 1
    fi
    quitChecks=$((quitChecks - 1))
    sleep 0.1
  done
fi

mkdir -p "$installDirectory"
rm -rf "$targetBundle"
ditto "$sourceBundle" "$targetBundle"
echo "Installed $targetBundle"

if [ "${OPEN_AFTER_INSTALL:-1}" = "1" ]; then
  open "$targetBundle"
fi
