## Heads-up: `dash-exclude` now follows glob rules, and more dashes are banned

`dash-exclude` patterns now match the way the built-in list does. `**/*.snap` reaches the
repository root, and `*` stays inside one directory. Change a bare `*.snap` to `**/*.snap`, and
`migrations/*.sql` to `migrations/**/*.sql` if it has to cover subdirectories. Plain directory names
still work.

The gate now also rejects numeric HTML references to dashes, the `horbar`, `dash`, and `hyphen`
entities, and the two-em, three-em, small, and fullwidth forms. Existing ones may stay, except under
`dash-force-zero: true`, where you must replace or exclude them.

The built-in exclusions now cover `.agents/`. For licenses they cover only `LICENSE`, `LICENSE.*`,
and `LICENSE-*`. Repositories whose default branch is not `main` can drop `dash-base-ref` if they
set it only to make pushes pass.
