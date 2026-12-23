#!/bin/sh
set -eu

checkSource="$(cd "$(dirname "$0")" && pwd)/checkTaskGroupReturns.swift"
workDirectory=$(mktemp -d)
trap 'rm -rf "$workDirectory"' EXIT

swiftc -O "$checkSource" -o "$workDirectory/check" > "$workDirectory/build.log" 2>&1 || {
  cat "$workDirectory/build.log"
  exit 1
}

failures=0
caseCount=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

expectResult() {
  caseCount=$((caseCount + 1))
  mkdir -p "$workDirectory/$1"
  printf '%s\n' "$2" > "$workDirectory/$1/Fixture.swift"
  if "$workDirectory/check" "$workDirectory/$1" > "$workDirectory/$1.log" 2>&1; then
    actual="pass"
  else
    actual="fail"
  fi
  if [ "$actual" != "$3" ]; then
    fail "$4 (expected $3, got $actual)"
  elif [ -n "${5:-}" ] && ! grep -qF "$5" "$workDirectory/$1.log"; then
    fail "$4 (output does not mention '$5')"
  else
    pass "$4"
  fi
}

expectResult tupleInDo 'group.addTask {
    do {
        return (index, .success(try await fetch()))
    } catch {
        return (index, .failure(error))
    }
}' fail "return inside do in a child fails" "Fixture.swift:3: return inside do/catch"

expectResult resultAfter 'group.addTask {
    let result: Result<Int, any Error>
    do {
        result = .success(try await fetch())
    } catch {
        result = .failure(error)
    }
    return (index, result)
}' pass "one return after the do/catch passes"

expectResult catchOnly 'group.addTask {
    let value: Int
    do {
        value = try await fetch()
    } catch let error as FetchError where error.isFatal {
        return nil
    }
    return value
}' fail "return inside catch fails"

expectResult nestedClosure 'group.addTask(priority: .low) {
    await withTaskCancellationHandler {
        do throws(FetchError) {
            return (index, try await fetch())
        } catch {
            return (index, 0)
        }
    } onCancel: {}
}' fail "return inside do in a closure nested in a child fails"

expectResult operationLabel 'group.addTaskUnlessCancelled(operation: {
    do { return try await fetch() } catch { return 0 }
})' fail "child passed as operation argument fails"

expectResult plainFunction 'func load() async -> Int {
    do {
        return try await fetch()
    } catch {
        return 0
    }
}' pass "do/catch return outside a task group passes"

expectResult otherAddTask 'func run() async -> Int {
    let task = try data.writes.addTask(draft)
    do {
        return try await fetch(task)
    } catch {
        return 0
    }
}' pass "a method named addTask without a closure passes"

expectResult stringLiteral 'group.addTask {
    let text = "do { return 1 } catch { return 2 }"
    let raw = #"do { return "x" }"#
    return text + raw
}' pass "braces and keywords inside strings are ignored"

expectResult afterChild 'group.addTask { await fetch() }
do {
    return try await other()
} catch {
    return 0
}' pass "do/catch after a child closure ends passes"

if [ "$failures" -gt 0 ]; then
  echo "task group return self-test: $failures of $caseCount cases failed"
  exit 1
fi
echo "task group return self-test: all $caseCount cases passed"
