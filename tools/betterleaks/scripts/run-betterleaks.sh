#!/usr/bin/env bash
set -uo pipefail

BL_BIN="${BL_BIN:-betterleaks}"
BL_ROOT="${BL_ROOT:-${GITHUB_WORKSPACE:-$PWD}}"
BL_SCAN="${BL_SCAN:-git}"
BL_PATH="${BL_PATH:-}"
BL_CONFIDENCE="${BL_CONFIDENCE:-medium}"
BL_REDACT="${BL_REDACT:-100}"
BL_REVISION="${BL_REVISION:-}"
BL_PR_RANGE="${BL_PR_RANGE:-false}"
BL_PR_BASE="${BL_PR_BASE:-}"
BL_PR_HEAD="${BL_PR_HEAD:-}"
BL_PLAN_ONLY="${BL_PLAN_ONLY:-false}"

fail() {
	printf '::error::%s\n' "$1" >&2
	exit 1
}

target="${BL_PATH:-$BL_ROOT}"

case "$BL_SCAN" in
git | dir) ;;
*) fail "scan must be 'git' or 'dir' (got '$BL_SCAN')" ;;
esac
[[ "$BL_CONFIDENCE" =~ ^(low|medium|high)$ ]] ||
	fail "confidence must be low, medium, or high (got '$BL_CONFIDENCE')"
[[ "$BL_REDACT" =~ ^(100|[0-9]{1,2})$ ]] ||
	fail "redact must be 0-100 (got '$BL_REDACT')"

# The action overrides HOME, so the image's baked safe.directory never loads and git
# calls the mounted workspace dubiously owned. GIT_CONFIG_* does not depend on HOME.
git_index="${GIT_CONFIG_COUNT:-0}"
export "GIT_CONFIG_KEY_${git_index}=safe.directory"
export "GIT_CONFIG_VALUE_${git_index}=*"
export GIT_CONFIG_COUNT=$((git_index + 1))

revision="$BL_REVISION"
if [ -z "$revision" ] && [ "$BL_PR_RANGE" = true ] && [ -n "$BL_PR_BASE" ]; then
	revision="${BL_PR_BASE}..${BL_PR_HEAD}"
fi

if [ "$BL_SCAN" = git ]; then
	[ -d "$target" ] || fail "path '$target' is not a directory"
	if [ "$(git -C "$target" rev-parse --is-shallow-repository 2>/dev/null)" = true ]; then
		fail "scan: git reads commit history; set fetch-depth: 0 on actions/checkout"
	fi
	command=git
else
	command=fs
	if [ -n "$revision" ]; then
		printf '::warning::revision and pr-range apply to scan: git only; ignored\n'
		revision=""
	fi
fi

args=("$command" "$target" --no-banner "--redact=$BL_REDACT" --confidence "$BL_CONFIDENCE")
if [ -n "$revision" ]; then
	args+=("--revision=$revision")
fi
# betterleaks loads neither a config nor an ignore file from the scanned repo on its own.
for config in .betterleaks.toml .gitleaks.toml; do
	if [ -f "$target/$config" ]; then
		args+=(--config "$target/$config")
		break
	fi
done
if [ -f "$target/.betterleaksignore" ]; then
	args+=(--ignore-file "$target/.betterleaksignore")
fi

if [ "$BL_PLAN_ONLY" = true ]; then
	printf 'plan: %s %s\n' "$BL_BIN" "${args[*]}"
	printf 'git: safe.directory at GIT_CONFIG_KEY_%s of %s\n' "$git_index" "$GIT_CONFIG_COUNT"
	exit 0
fi

command -v "$BL_BIN" >/dev/null 2>&1 || fail "betterleaks binary '$BL_BIN' not on PATH"

"$BL_BIN" "${args[@]}"
rc=$?

[ "$rc" -eq 0 ] || fail "betterleaks failed (exit $rc)"
