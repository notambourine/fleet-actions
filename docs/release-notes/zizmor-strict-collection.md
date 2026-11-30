## Heads-up: zizmor fails on files it cannot parse

The `zizmor` gate now fails when a workflow, action, Dependabot, or pre-commit file has a syntax
or schema error. Before, zizmor warned, skipped the file, and passed without auditing it.

Nothing changes until your repository moves its `fleet-ci` pin to this release. The pull request
that moves the pin runs the new gate, so fix any file it names on that branch before you merge it.
