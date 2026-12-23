#!/bin/sh
set -eu

checkScript="$(cd "$(dirname "$0")" && pwd)/checkSupervisedPolling.sh"
workDirectory=$(mktemp -d)
trap 'rm -rf "$workDirectory"' EXIT

failures=0
caseCount=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

writeFixture() {
  mkdir -p "$workDirectory/$1/$(dirname "$2")"
  printf '%s\n' "$3" > "$workDirectory/$1/$2"
}

expectResult() {
  caseCount=$((caseCount + 1))
  if sh "$checkScript" "$workDirectory/$1" > "$workDirectory/$1.log" 2>&1; then
    actual="pass"
  else
    actual="fail"
  fi
  if [ "$actual" != "$2" ]; then
    fail "$3 (expected $2, got $actual)"
  elif [ -n "${4:-}" ] && ! grep -qF "$4" "$workDirectory/$1.log"; then
    fail "$3 (output does not mention '$4')"
  else
    pass "$3"
  fi
}

writeFixture rawLoop Sources/BethCore/Fixture.swift 'func poll() async {
    while !Task.isCancelled {
        await refresh()
    }
}'
expectResult rawLoop fail "a raw polling loop fails" "Sources/BethCore/Fixture.swift:2"

writeFixture comparedLoop Sources/Beth/Fixture.swift 'func poll() async {
    while Task.isCancelled == false {
        await refresh()
    }
}'
expectResult comparedLoop fail "a loop that compares Task.isCancelled fails"

writeFixture conditionLoop Sources/Beth/Fixture.swift 'func poll() async {
    while isEnabled && !Task.isCancelled {
        await refresh()
    }
}'
expectResult conditionLoop fail "a loop with a further condition fails"

writeFixture repeatLoop Sources/Beth/Fixture.swift 'func poll() async {
    repeat {
        await refresh()
    } while !Task.isCancelled
}'
expectResult repeatLoop fail "a repeat loop fails"

writeFixture guardOnly Sources/Beth/Fixture.swift 'func scan() async {
    for item in items {
        guard !Task.isCancelled else { return }
        await handle(item)
    }
}'
expectResult guardOnly pass "a cancellation guard inside a for loop passes"

writeFixture noLoop Sources/Beth/Fixture.swift 'let whileLoopsAreAllowed = Task.isCancelled'
expectResult noLoop pass "a name that only contains the words passes"

writeFixture pollerItself Sources/BethCore/Resilience/SupervisedPoller.swift 'func run() async {
    while !Task.isCancelled {
        await operation()
    }
}'
expectResult pollerItself pass "the supervised poller loop passes"

writeFixture pollerTwice Sources/BethCore/Resilience/SupervisedPoller.swift 'func run() async {
    while !Task.isCancelled {
        await operation()
    }
    while !Task.isCancelled {
        await other()
    }
}'
expectResult pollerTwice fail "a second loop in the poller file fails"

writeFixture rowReader Sources/BethCore/Insights/InsightT3SessionReader.swift 'func read() {
    while !Task.isCancelled {
        step()
    }
}'
expectResult rowReader pass "the listed row reader passes"

writeFixture sameNameElsewhere Sources/Beth/SupervisedPoller.swift 'func run() async {
    while !Task.isCancelled {
        await operation()
    }
}'
expectResult sameNameElsewhere fail "a file with the same name in another folder fails"

writeFixture testsAreNotScanned Tests/BethCoreTests/FixtureTests.swift 'func wait() async {
    while !Task.isCancelled {
        await Task.yield()
    }
}'
mkdir -p "$workDirectory/testsAreNotScanned/Sources"
expectResult testsAreNotScanned pass "loops in Tests are not checked"

if [ "$failures" -gt 0 ]; then
  echo "supervised polling self-test: $failures of $caseCount cases failed"
  exit 1
fi
echo "supervised polling self-test: all $caseCount cases passed"
