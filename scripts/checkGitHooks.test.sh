#!/bin/sh
set -u

sourceRoot=$(cd "$(dirname "$0")/.." && pwd -P)
workRoot=$(mktemp -d)
trap 'rm -rf "$workRoot"' EXIT
failures=0

expectResult() {
  description=$1
  expected=$2
  shift 2
  if "$@" >/dev/null 2>&1; then actual=pass; else actual=fail; fi
  if [ "$actual" = "$expected" ]; then
    echo "PASS: $description"
  else
    echo "FAIL: $description (expected $expected, got $actual)"
    failures=$((failures + 1))
  fi
}

toolsRoot="$workRoot/tools"
mkdir -p "$toolsRoot"
for tool in sh git grep tr awk sort dirname cat; do
  ln -s "$(command -v "$tool")" "$toolsRoot/$tool"
done
withoutGitleaks() {
  PATH="$toolsRoot" "$@"
}
if command -v gitleaks >/dev/null 2>&1; then hasGitleaks=1; else hasGitleaks=0; fi
fakeToken="ghp_$(printf 'aB3dE5fG7hJ9kL1mN3pQ5rS7tV9wX1yZ3aB5')"

git init -q --bare "$workRoot/origin.git"
git init -q -b main "$workRoot/repo"
cd "$workRoot/repo" || exit 1
cp -R "$sourceRoot/.githooks" .githooks
mkdir -p scripts
cp "$sourceRoot/scripts/checkManualUpdated.sh" scripts/checkManualUpdated.sh
chmod +x scripts/checkManualUpdated.sh
git config core.hooksPath .githooks
git config user.name Tester
git config user.email tester@example.com
git remote add origin "$workRoot/origin.git"
printf 'forbiddenword\n' > .leakcheck
printf '.leakcheck\n' > .gitignore

git add .gitignore
expectResult "clean commit passes" pass git commit -q -m "Add ignore file"
printf 'hello forbiddenword\n' > notes.txt
git add notes.txt
expectResult "content match blocks the commit" fail git commit -q -m "Add notes"
git reset -q notes.txt
printf 'hello\n' > forbiddenword.txt
git add forbiddenword.txt
expectResult "file name match blocks the commit" fail git commit -q -m "Add file"
git reset -q forbiddenword.txt
rm -f forbiddenword.txt
printf 'hello\n' > clean.txt
git add clean.txt
expectResult "commit message match blocks the commit" fail git commit -q -m "Mention forbiddenword"
expectResult "clean message passes" pass git commit -q -m "Add clean file"
expectResult "push to main is blocked" fail git push -q origin main
git switch -q -c feature
printf 'more forbiddenword\n' > leak.txt
git add leak.txt
git commit -q --no-verify -m "Fixture commit that skipped the hook"
expectResult "push of a branch with a leaking commit is blocked" fail git push -q origin feature
git reset -q --hard HEAD~1
expectResult "push of a clean branch passes" pass git push -q origin feature
printf '# leakcheck-starter: delete this line after adding personal patterns\nforbiddenword\n' > .leakcheck
printf 'x\n' > other.txt
git add other.txt
expectResult "starter file without gitleaks blocks the commit" fail withoutGitleaks git commit -q -m "Add other"
if [ "$hasGitleaks" -eq 1 ]; then
  expectResult "starter file with gitleaks and a clean change passes" pass git commit -q -m "Add other"
  git reset -q --hard HEAD~1
  printf 'x\n' > other.txt
  git add other.txt
  printf 'forbiddenword\n' > other.txt
  git add other.txt
  expectResult "starter file still blocks its own patterns" fail git commit -q -m "Add other"
  printf '%s\n' "$fakeToken" > other.txt
  git add other.txt
  expectResult "starter file with a token in the change blocks the commit" fail git commit -q -m "Add other"
  printf 'x\n' > other.txt
  git add other.txt
  expectResult "starter file with a token in the commit message blocks the commit" fail git commit -q -m "Token $fakeToken"
else
  echo "SKIP: starter file cases that need gitleaks"
fi

git reset -q HEAD
rm -f other.txt
printf 'forbiddenword\n' > .leakcheck
git switch -q main
mkdir -p Sources docs
printf 'source\n' > Sources/app.swift
git add Sources/app.swift
expectResult "source file commit passes" pass git commit -q -m "Add app source"
git switch -q -c feature-no-manual
printf 'source changed\n' > Sources/app.swift
git add Sources/app.swift
expectResult "source-only change commit passes" pass git commit -q -m "Change app source"
expectResult "push with a source change and no manual is blocked" fail git push -q origin feature-no-manual
git switch -q -c feature-with-manual main
printf 'source changed again\n' > Sources/app.swift
printf 'how to use the app\n' > docs/MANUAL.md
git add Sources/app.swift docs/MANUAL.md
expectResult "source change with manual commit passes" pass git commit -q -m "Change app source and manual"
expectResult "push with a source change and an updated manual passes" pass git push -q origin feature-with-manual
git switch -q -c feature-docs-only main
mkdir -p docs
printf 'plan\n' > docs/PLAN.md
git add docs/PLAN.md
expectResult "docs-only change commit passes" pass git commit -q -m "Add plan"
expectResult "push of a docs-only change passes" pass git push -q origin feature-docs-only

git worktree add -q "$workRoot/linked" -b feature-linked main
cp -R .githooks "$workRoot/linked/.githooks"
cp -R scripts "$workRoot/linked/scripts"
cd "$workRoot/linked" || exit 1
printf 'linked forbiddenword\n' > linked.txt
git add linked.txt
expectResult "linked worktree uses the main checkout's .leakcheck and blocks a match" fail git commit -q -m "Add linked notes"
printf 'linked clean\n' > linked.txt
git add linked.txt
expectResult "linked worktree clean commit passes with the main checkout's .leakcheck" pass git commit -q -m "Add linked file"
printf 'otherword\n' > .leakcheck
printf 'linked otherword\n' > linked.txt
git add linked.txt
expectResult "linked worktree's own .leakcheck takes precedence" fail git commit -q -m "Change linked file"
git reset -q linked.txt
rm -f .leakcheck
mv "$workRoot/repo/.leakcheck" "$workRoot/repo/.leakcheck.saved"
printf 'linked clean again\n' > linked.txt
git add linked.txt
expectResult "missing .leakcheck without gitleaks blocks the commit" fail withoutGitleaks git commit -q -m "Change linked file again"
if [ "$hasGitleaks" -eq 1 ]; then
  expectResult "missing .leakcheck with gitleaks and a clean change passes" pass git commit -q -m "Change linked file again"
  git reset -q --hard HEAD~1
  printf '%s\n' "$fakeToken" > linked.txt
  git add linked.txt
  expectResult "missing .leakcheck with a token in the change blocks the commit" fail git commit -q -m "Change linked file again"
  printf 'linked clean again\n' > linked.txt
  git add linked.txt
  expectResult "missing .leakcheck with a token in the commit message blocks the commit" fail git commit -q -m "Token $fakeToken"
  printf '%s\n' "$fakeToken" > linked.txt
  git add linked.txt
  git commit -q --no-verify -m "Fixture commit that skipped the hook"
  expectResult "missing .leakcheck: push of a new branch with a token is blocked" fail git push -q origin feature-linked
  git reset -q --hard HEAD~1
  expectResult "missing .leakcheck: push of a clean new branch passes" pass git push -q origin feature-linked
  expectResult "missing .leakcheck: push to main is still blocked" fail git push -q origin HEAD:main
else
  echo "SKIP: missing .leakcheck cases that need gitleaks"
fi
git reset -q linked.txt
mv "$workRoot/repo/.leakcheck.saved" "$workRoot/repo/.leakcheck"
printf '\n# only a comment\n' > "$workRoot/repo/.leakcheck"
git add linked.txt
expectResult "main checkout .leakcheck without usable patterns blocks the commit" fail git commit -q -m "Change linked file once more"
git reset -q linked.txt
printf 'forbiddenword\n' > "$workRoot/repo/.leakcheck"
cd "$workRoot/repo" || exit 1

if [ "$failures" -ne 0 ]; then
  echo "git hook self-test: $failures case(s) failed"
  exit 1
fi
echo "git hook self-test: all cases passed"
