## Action required: betterleaks 2 changes ignore files, configs, and one input

The `betterleaks` gate now runs betterleaks 2.0.3. A repository with none of the three below
needs no change.

- **`betterleaks-log-opts` is now `betterleaks-revision`.** betterleaks 2 no longer accepts
  `git log` arguments. Pass a revision or an `A..B` range, such as `origin/main..HEAD`. A call
  that still sets `betterleaks-log-opts` fails as an unknown input.
- **Regenerate `.betterleaksignore`.** Entries are now SHA-256 hashes of the secret value, not
  `commit:file:rule:line` locations. Old entries no longer match, so the findings they hid fail
  the gate. `.gitleaksignore` is no longer read. Create each entry with
  `printf '%s' "$SECRET" | betterleaks fingerprint`.
- **Update a custom `.betterleaks.toml` or `.gitleaks.toml`.** Unknown fields now fail the scan,
  including `allowlist`, `entropy`, and `secretGroup`. The
  [betterleaks v2 migration guide](https://github.com/betterleaks/betterleaks/blob/v2.0.3/docs/v2_migration.md#configuration-changes)
  lists each replacement.

`scan-mode: dir` and `betterleaks-pr-range` work as before.
