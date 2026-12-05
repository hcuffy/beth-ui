#!/bin/sh
set -u

reportDirectories="$HOME/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports"
attemptLimit="${CRASH_REPORT_ATTEMPTS:-6}"
attemptDelaySeconds="${CRASH_REPORT_DELAY_SECONDS:-5}"

findNewestReport() {
  newestReport=""
  for directory in $reportDirectories; do
    [ -d "$directory" ] || continue
    for report in "$directory"/swiftpm-testing-helper*.ips "$directory"/BethPackageTests*.ips; do
      [ -f "$report" ] || continue
      if [ -z "$newestReport" ] || [ "$report" -nt "$newestReport" ]; then
        newestReport="$report"
      fi
    done
  done
}

attempt=0
findNewestReport
while [ -z "$newestReport" ] && [ "$attempt" -lt "$attemptLimit" ]; do
  attempt=$((attempt + 1))
  sleep "$attemptDelaySeconds"
  findNewestReport
done

if [ -z "$newestReport" ]; then
  echo "No crash report found for swiftpm-testing-helper or BethPackageTests."
  exit 0
fi

echo "Crash report: $(basename "$newestReport")"

python3 - "$newestReport" <<'PYTHON'
import json
import os
import sys

reportPath = sys.argv[1]
with open(reportPath, encoding="utf-8", errors="replace") as handle:
    parts = handle.read().split("\n", 1)
try:
    report = json.loads(parts[1])
except (IndexError, ValueError) as error:
    print("Could not parse the crash report:", error)
    sys.exit(0)

images = report.get("usedImages", [])
frameLimit = 80


def imageName(index):
    if isinstance(index, int) and 0 <= index < len(images):
        image = images[index]
        return os.path.basename(image.get("name") or image.get("path") or "?")
    return "?"


def printFrames(frames):
    for position, frame in enumerate(frames[:frameLimit]):
        symbol = frame.get("symbol")
        if symbol:
            location = "{} + {}".format(symbol, frame.get("symbolLocation", 0))
        else:
            location = "offset {}".format(frame.get("imageOffset", 0))
        print("  {:3d} {}  {}".format(position, imageName(frame.get("imageIndex")), location))


exception = report.get("exception", {})
print("Exception:", exception.get("type"), exception.get("signal"), exception.get("subtype"))
termination = report.get("termination", {})
print("Termination:", termination.get("namespace"), termination.get("indicator"), termination.get("code"))

for library, messages in (report.get("asi") or {}).items():
    print("Abort message ({}):".format(library))
    for message in messages:
        print("  ", message)

threads = report.get("threads", [])
faultingThread = report.get("faultingThread")
if isinstance(faultingThread, int) and 0 <= faultingThread < len(threads):
    thread = threads[faultingThread]
    print("Crashed thread {} {}".format(faultingThread, thread.get("name") or thread.get("queue") or ""))
    printFrames(thread.get("frames", []))

lastException = report.get("lastExceptionBacktrace")
if lastException:
    print("Last Exception Backtrace:")
    printFrames(lastException)
PYTHON
