#!/bin/bash
# Assert the root package.json pins an exact version of a corepack-managed package manager.
#
# Root only: workspaces inherit the field, and corepack reads the root manifest.
# A repo with no package.json is not a JavaScript repo and passes silently, so
# consumers can leave the input on by default.
set -euo pipefail

ROOT="${1:-.}"
MANIFEST="$ROOT/package.json"

if [ ! -f "$MANIFEST" ]; then
	echo "no package.json at the root; nothing to assert"
	exit 0
fi

PM=$(jq -r '.packageManager // empty' "$MANIFEST")

# Corepack provisions pnpm and yarn only. npm ships with Node and ignores the
# field, so the Node pin already fixes its version and any value here is inert.
case "${PM%%@*}" in
pnpm | yarn) MANAGER="${PM%%@*}" ;;
*)
	if [ -f "$ROOT/pnpm-lock.yaml" ]; then
		MANAGER=pnpm
	elif [ -f "$ROOT/yarn.lock" ]; then
		MANAGER=yarn
	else
		echo "no pnpm or yarn lockfile and packageManager names neither; npm ships with Node, nothing to assert"
		exit 0
	fi
	;;
esac

if [ -z "$PM" ]; then
	echo "::error file=package.json::package.json declares no packageManager. Run \`corepack use ${MANAGER}@<version>\`."
	exit 1
fi

if [ "${PM%%@*}" != "$MANAGER" ]; then
	echo "::error file=package.json::packageManager is '${PM}' but the repo locks with ${MANAGER}. Run \`corepack use ${MANAGER}@<version>\`."
	exit 1
fi

# A bare name lets corepack resolve whatever is newest, which defeats the pin.
# The trailing hash corepack writes is optional and anything after the version is fine.
if [[ ! "$PM" =~ ^[a-z]+@[0-9]+\.[0-9]+\.[0-9]+([-+].*)?$ ]]; then
	echo "::error file=package.json::packageManager must pin an exact ${MANAGER} version, got '${PM}'"
	exit 1
fi

echo "packageManager: ${PM}"
