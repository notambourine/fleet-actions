#!/usr/bin/env bash
set -uo pipefail

MC_ROOT="${MC_ROOT:-${GITHUB_WORKSPACE:-$PWD}}"
MC_BASE="${MC_BASE:-}"
MC_MIN_RISK="${MC_MIN_RISK:-high}"
MC_EXCLUDE_PATHS="${MC_EXCLUDE_PATHS:-}"

ACTION_DIR="$(cd "$(dirname "$0")/.." && pwd)"

fail() {
	printf '::error::%s\n' "$1" >&2
	exit 1
}

[[ "$MC_MIN_RISK" =~ ^(low|medium|high|critical)$ ]] ||
	fail "min-risk must be low, medium, high, or critical (got '$MC_MIN_RISK')"

# A branch's first push reports an all-zero "before".
if [ -z "$MC_BASE" ] || [[ "$MC_BASE" =~ ^0+$ ]]; then
	printf '::notice::malcontent: this event names no base commit, so there is nothing to diff\n'
	exit 0
fi
git -C "$MC_ROOT" cat-file -e "${MC_BASE}^{commit}" 2>/dev/null ||
	fail "base commit '$MC_BASE' is not in the checkout; set fetch-depth: 0 on actions/checkout"
# A base branch that moved on would otherwise count its own commits as this change.
base=$(git -C "$MC_ROOT" merge-base "$MC_BASE" HEAD 2>/dev/null) || base="$MC_BASE"

globs=()
while IFS= read -r glob; do
	[ -n "$glob" ] && globs+=("$glob")
done <<<"$MC_EXCLUDE_PATHS"

excluded() {
	local glob
	for glob in ${globs[@]+"${globs[@]}"}; do
		# shellcheck disable=SC2053 # the right side is a glob on purpose
		[[ "$1" == $glob ]] && return 0
	done
	return 1
}

changed() {
	git -C "$MC_ROOT" diff --no-renames --name-only -z "--diff-filter=$1" "$base" HEAD |
		while IFS= read -r -d '' path; do
			excluded "$path" || printf '%s\0' "$path"
		done
}

work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/malcontent.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/scan/base" "$work/scan/head"

# A deleted file adds no behavior, and an added one has no base side.
changed AM >"$work/head.list"
changed M >"$work/base.list"
if [ ! -s "$work/head.list" ]; then
	echo "malcontent: the change adds or modifies no scanned file"
	exit 0
fi

stage() {
	[ -s "$work/$1.list" ] || return 0
	git -C "$MC_ROOT" --literal-pathspecs --work-tree="$work/scan/$1" restore --source="$2" \
		--worktree --pathspec-from-file="$work/$1.list" --pathspec-file-nul
}
stage head HEAD || fail "could not stage the changed files at HEAD"
stage base "$base" || fail "could not stage the changed files at $base"

command -v docker >/dev/null 2>&1 || fail "docker is not on PATH; malcontent runs from its image"
image=$(docker build -q "$ACTION_DIR") || fail "could not build the pinned malcontent image"
# The image runs as its own user, and mktemp made the tree private to this one.
chmod -R a+rX "$work/scan"

out=$(docker run --rm --network none -v "$work/scan:/scan:ro" "$image" \
	--format simple --min-risk "$MC_MIN_RISK" diff /scan/base /scan/head)
rc=$?
printf '%s\n' "$out"
[ "$rc" -eq 0 ] || fail "malcontent failed (exit $rc)"

# diff exits 0 whatever it finds: a "+" line is a behavior the base lacks.
hits=0
file=""
added=""
report() {
	[ -n "$added" ] || return 0
	printf '::error::malcontent: %s adds %s-or-higher behavior:%s\n' "$file" "$MC_MIN_RISK" "$added"
	hits=$((hits + 1))
	added=""
}
while IFS= read -r line; do
	case "$line" in
	'+++ '* | '*** '* | '--- '*)
		report
		file="${line#*/scan/head/}"
		;;
	+*) added="$added ${line#+}" ;;
	esac
done <<<"$out"
report

[ "$hits" -eq 0 ] || fail "malcontent: $hits file(s) add $MC_MIN_RISK-or-higher behavior"
echo "malcontent: no new $MC_MIN_RISK-or-higher behavior"
