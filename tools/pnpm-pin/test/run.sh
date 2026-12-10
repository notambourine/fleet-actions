#!/bin/bash
# Behavior tests for scripts/check-package-manager.sh. Each case writes a
# package.json, and optionally a lockfile, into a throwaway directory and asserts
# the exit code plus one output substring. No git repo is needed: the check reads one file.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/scripts/check-package-manager.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fails=0
cases=0

# run_case <name> <manifest-or-NONE> <want-rc> <output-substring> [lockfile]
run_case() {
	local name="$1" manifest="$2" want_rc="$3" want_out="$4" lockfile="${5:-}" dir out rc ok=1
	cases=$((cases + 1))
	dir="$TMP/case-$cases"
	mkdir -p "$dir"
	if [ "$manifest" != NONE ]; then
		printf '%s\n' "$manifest" >"$dir/package.json"
	fi
	if [ -n "$lockfile" ]; then
		: >"$dir/$lockfile"
	fi
	out=$("$CHECK" "$dir" 2>&1)
	rc=$?
	[ "$rc" -eq "$want_rc" ] || ok=0
	case "$out" in *"$want_out"*) ;; *) ok=0 ;; esac
	if [ "$ok" -eq 1 ]; then
		echo "ok   ${name}"
	else
		fails=$((fails + 1))
		echo "FAIL ${name} (rc=${rc} want=${want_rc}, output must contain '${want_out}')"
		printf '%s\n' "$out" | sed 's/^/     /'
	fi
}

run_case "no package.json passes" NONE 0 "nothing to assert"
# shellcheck disable=SC2016 # the backticks are the literal message
run_case "pnpm repo, missing packageManager fails" '{"name":"x"}' 1 \
	'declares no packageManager. Run `corepack use pnpm@<version>`.' pnpm-lock.yaml
run_case "pnpm repo, empty packageManager fails" '{"packageManager":""}' 1 \
	"corepack use pnpm@<version>" pnpm-lock.yaml
run_case "pnpm repo, exact pin passes" '{"packageManager":"pnpm@10.4.1"}' 0 \
	"packageManager: pnpm@10.4.1" pnpm-lock.yaml
run_case "pnpm repo, npm pin fails" '{"packageManager":"npm@11.0.0"}' 1 \
	"the repo locks with pnpm" pnpm-lock.yaml
run_case "yarn repo, missing packageManager fails" '{"name":"x"}' 1 \
	"corepack use yarn@<version>" yarn.lock
run_case "npm repo, missing packageManager passes" '{"name":"x"}' 0 \
	"nothing to assert" package-lock.json
run_case "npm repo, npm packageManager passes" '{"packageManager":"npm@11.0.0"}' 0 \
	"nothing to assert" package-lock.json
run_case "npm repo, pnpm packageManager is still checked" '{"packageManager":"pnpm"}' 1 \
	"must pin an exact pnpm version" package-lock.json
run_case "no lockfile, missing packageManager passes" '{"name":"x"}' 0 "nothing to assert"
run_case "bare name fails" '{"packageManager":"pnpm"}' 1 "must pin an exact pnpm version"
run_case "range fails" '{"packageManager":"pnpm@^10.0.0"}' 1 "must pin an exact pnpm version"
run_case "major only fails" '{"packageManager":"pnpm@10"}' 1 "must pin an exact pnpm version"
run_case "minor only fails" '{"packageManager":"pnpm@10.4"}' 1 "must pin an exact pnpm version"
run_case "latest tag fails" '{"packageManager":"pnpm@latest"}' 1 "must pin an exact pnpm version"
run_case "exact version passes" '{"packageManager":"pnpm@10.4.1"}' 0 "packageManager: pnpm@10.4.1"
run_case "corepack hash passes" \
	'{"packageManager":"pnpm@10.4.1+sha512.abc"}' 0 "packageManager: pnpm@10.4.1+sha512.abc"
run_case "prerelease passes" '{"packageManager":"pnpm@10.4.1-rc.1"}' 0 "packageManager: pnpm@10.4.1-rc.1"
run_case "yarn passes" '{"packageManager":"yarn@4.6.0"}' 0 "packageManager: yarn@4.6.0"

# A manifest jq cannot parse must not read as a pass.
cases=$((cases + 1))
dir="$TMP/broken"
mkdir -p "$dir"
printf '{"packageManager": \n' >"$dir/package.json"
if "$CHECK" "$dir" >/dev/null 2>&1; then
	fails=$((fails + 1))
	echo "FAIL unparseable package.json must not pass"
else
	echo "ok   unparseable package.json fails"
fi

echo
echo "${cases} cases, ${fails} failed"
[ "$fails" -eq 0 ]
