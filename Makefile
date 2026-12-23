.PHONY: build test test-release lint format app install universal dmg clean check icon

build:
	swift build

test:
	swift test

test-release:
	swift test -c release

lint:
	swift format lint --strict --recursive Package.swift Sources Tests scripts
	swift scripts/checkNoComments.swift
	swift scripts/checkParameterCount.swift Sources
	swift scripts/checkTaskGroupReturns.swift Sources Tests
	sh scripts/checkTaskGroupReturns.test.sh >/dev/null
	sh scripts/checkSupervisedPolling.sh
	sh scripts/checkSupervisedPolling.test.sh >/dev/null
	for script in scripts/*.sh .githooks/*; do sh -n "$$script" || exit 1; done
	sh scripts/checkScriptComments.sh scripts/*.sh .githooks/* .github/workflows/*.yml .github/dependabot.yml Makefile
	sh scripts/checkWorkflowPins.sh .github/workflows
	sh scripts/checkWorkflowPins.test.sh >/dev/null
	sh scripts/checkManualUpdated.sh
	sh scripts/checkGitHooks.test.sh >/dev/null
	sh scripts/checkSecurityInvariants.sh

format:
	swift format --in-place --recursive Package.swift Sources Tests scripts

check: lint build test

app:
	sh scripts/buildApp.sh

universal:
	UNIVERSAL=1 sh scripts/buildApp.sh

dmg:
	sh scripts/makeDmg.sh

install: app
	sh scripts/installApp.sh

clean:
	rm -rf .build build dist

icon:
	sh scripts/makeIcon.sh
