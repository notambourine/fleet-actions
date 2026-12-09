# pnpm-pin

Assert the root `package.json` pins an exact `packageManager` version in a pnpm or yarn repo.

An unpinned package manager means corepack resolves whatever is newest at install time,
so two runs of the same commit can install through different resolvers. That is the same
class of drift a lockfile exists to remove, one level up.

The check applies when the root holds a `pnpm-lock.yaml` or `yarn.lock`, or when
`packageManager` already names pnpm or yarn. Every other repo passes: npm ships with Node
and ignores the field, so the Node pin already fixes its version.

Root only: workspaces inherit the field, and corepack reads the root manifest. A repo
with no `package.json` passes silently, so consumers can leave the input on by default.

Accepted: `pnpm@10.4.1`, a corepack hash suffix (`pnpm@10.4.1+sha512.abc`), and a prerelease
(`pnpm@10.4.1-rc.1`). Rejected: a missing field, a bare name, a range, a partial version,
`latest`, and a manager other than the one the lockfile belongs to.

`test/run.sh` covers all of those plus a manifest `jq` cannot parse, which must fail
rather than read as a pass.
