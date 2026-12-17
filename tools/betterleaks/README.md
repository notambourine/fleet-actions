# betterleaks

Scan commit history or the worktree for secrets from a digest-pinned image.

## Why the image is the pin

The `Dockerfile` digest is the dependency pin Dependabot updates. The runner verifies the
digest before starting the container.

Engine and rule updates require a digest bump.

Docker container actions are Linux-only, so the action no longer runs on macOS or
Windows runners.

## Scan modes

`git` scans commit history and requires `fetch-depth: 0`. Findings are tied to commits.

`dir` scans the files on disk only. `betterleaks-revision` and `betterleaks-pr-range` narrow
a `git` scan and are ignored with a warning under `dir`.

Validation is disabled. A `.betterleaks.toml` or `.gitleaks.toml` at the scan path is passed
as `--config` and a `.betterleaksignore` as `--ignore-file`; betterleaks loads neither on its
own. `--redact=100` hides matched values from logs.

Trap: a scan that cannot finish, such as a `betterleaks-revision` naming a commit the
checkout lacks, exits 1 like a finding.

## Tests

Run `test/run.sh`. `betterleaks-self-scan` in `self-test.yml` tests the container action.
