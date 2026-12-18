#!/bin/bash
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="$ROOT/scripts/run-malcontent.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fails=0
cases=0

# Stands in for the image: records its arguments, keeps a copy of the mounted tree, and
# replays the diff output a case asks for.
STUB="$TMP/stub"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/bin/bash
if [ "$1" = build ]; then
	[ "${STUB_BUILD_RC:-0}" -eq 0 ] || exit 1
	echo "sha256:stub"
	exit 0
fi
printf '%s\n' "$*" >"$STUB_DIR/args"
for arg in "$@"; do
	case "$arg" in
	*:/scan:ro)
		rm -rf "$STUB_DIR/snap"
		cp -R "${arg%:/scan:ro}" "$STUB_DIR/snap"
		;;
	esac
done
[ -z "${STUB_OUT:-}" ] || printf '%b' "$STUB_OUT"
exit "${STUB_RC:-0}"
EOF
chmod +x "$STUB/docker"

commit() {
	git -C "$1" add -A 2>/dev/null
	git -C "$1" -c commit.gpgsign=false -c user.email=t@e -c user.name=t commit -qm "$2" 2>/dev/null
}

repo="$TMP/repo"
mkdir -p "$repo/vendor"
git -C "$repo" init -q -b main 2>/dev/null
printf 'one\n' >"$repo/app.js"
printf 'gone\n' >"$repo/old.sh"
commit "$repo" c1
first=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" switch -q -c side 2>/dev/null
printf 'side\n' >"$repo/app.js"
commit "$repo" side
side=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" switch -q main 2>/dev/null
printf 'two\n' >"$repo/app.js"
printf 'new\n' >"$repo/new file.js"
printf 'dep\n' >"$repo/vendor/dep.js"
git -C "$repo" rm -q old.sh 2>/dev/null
commit "$repo" c2

run_case() {
	local name="$1" want_rc="$2" want_out="$3" out rc ok=1
	shift 3
	cases=$((cases + 1))
	rm -rf "$STUB/args" "$STUB/snap"
	out=$(env PATH="$STUB:$PATH" STUB_DIR="$STUB" MC_ROOT="$repo" MC_BASE="$first" "$@" bash "$RUN" 2>&1)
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

check() {
	local name="$1"
	shift
	cases=$((cases + 1))
	if "$@"; then
		echo "ok   ${name}"
	else
		fails=$((fails + 1))
		echo "FAIL ${name}"
	fi
}

ran() { [ -f "$STUB/args" ]; }
skipped() { [ ! -f "$STUB/args" ]; }
args_have() { grep -qF -- "$1" "$STUB/args"; }
staged() { [ -f "$STUB/snap/$1" ]; }
unstaged() { [ ! -e "$STUB/snap/$1" ]; }
holds() { [ "$(cat "$STUB/snap/$1")" = "$2" ]; }

# \342\210\264 is the separator malcontent prints between an added file's tree and path.
ADDED='+++ added: /scan/head \342\210\264 /scan/head/new file.js\n+exec/shell/reverse\n+net/download\n'
REMOVED='*** changed (0 added, 1 removed): /scan/head/app.js\n-net/http\n'

run_case "passes a clean diff" 0 "no new high-or-higher behavior"
check "stages an added file" staged "head/new file.js"
check "stages a modified file at HEAD" holds head/app.js two
check "stages a modified file at the base" holds base/app.js one
check "leaves an added file out of the base" unstaged "base/new file.js"
check "leaves a deleted file out" unstaged base/old.sh
check "diffs the two trees" args_have "--format simple --min-risk high diff /scan/base /scan/head"
check "cuts the network" args_have "--network none"
check "mounts the trees read-only" args_have ":/scan:ro sha256:stub"

run_case "fails on an added behavior" 1 "new file.js adds high-or-higher behavior: exec/shell/reverse net/download" \
	STUB_OUT="$ADDED"
run_case "counts the files that fail" 1 "1 file(s) add high-or-higher behavior" STUB_OUT="$ADDED"
run_case "passes a removed behavior" 0 "no new high-or-higher behavior" STUB_OUT="$REMOVED"
run_case "fails when malcontent errors" 1 "malcontent failed (exit 2)" STUB_RC=2
run_case "fails when the image does not build" 1 "could not build the pinned malcontent image" \
	STUB_BUILD_RC=1

run_case "sets the risk floor" 0 "no new critical-or-higher behavior" MC_MIN_RISK=critical
check "passes the risk floor on" args_have "--min-risk critical"
run_case "rejects an unknown risk" 1 "min-risk must be low, medium, high, or critical" \
	MC_MIN_RISK=severe

run_case "excludes a path" 0 "no new" MC_EXCLUDE_PATHS="vendor/*"
check "leaves an excluded file out" unstaged head/vendor/dep.js
check "keeps the other files" staged head/app.js
run_case "passes when every file is excluded" 0 "adds or modifies no scanned file" \
	MC_EXCLUDE_PATHS="*"
check "skips the scan with nothing staged" skipped

run_case "passes with no base" 0 "nothing to diff" MC_BASE=
check "skips the scan with no base" skipped
run_case "passes a first push" 0 "nothing to diff" MC_BASE=0000000000000000000000000000000000000000
run_case "rejects a base the checkout lacks" 1 "set fetch-depth: 0" \
	MC_BASE=1111111111111111111111111111111111111111

run_case "measures from the merge base" 0 "no new" MC_BASE="$side"
check "ignores the base branch's own commits" holds base/app.js one
check "ran the scan" ran

if command -v shellcheck >/dev/null 2>&1; then
	check "shellcheck clean" shellcheck -s bash "$RUN"
fi

echo
echo "${cases} cases, ${fails} failed"
[ "$fails" -eq 0 ]
