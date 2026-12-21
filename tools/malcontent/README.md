# malcontent

Fail when a change adds high-risk behavior, measured with `mal diff` from a digest-pinned image.

## What runs

The action stages the files a change adds or modifies, once at the base commit and once at
`HEAD`, and runs `mal diff` over the two trees with the network off. A behavior at
`min-risk` or above that the base lacks fails the job. Behavior the base already has never
fails, so a repository adopts the gate without a baseline.

The base is the pull request's base or the commit a push replaced. An event with neither,
such as a schedule or a branch's first push, passes with a notice.

Trap: a base commit the checkout lacks fails the step. That is a shallow checkout, or a
force-push that dropped the replaced commit.

## Dependency pin

`Dockerfile` pins `cgr.dev/chainguard/malcontent` by digest, and Dependabot rewrites it. The
engine and its YARA rules ship in the image, so a rule update is a digest bump.

The script builds that Dockerfile and runs the image itself instead of using a container
action, so staging can use the runner's git.

## Tests

Run `test/run.sh`. `malcontent-planted` in `self-test.yml` runs the image against a
planted reverse shell.
