# NerdFlair

Follow `CONTRIBUTING.md`: run `bash tests/test-nerdflair.sh` and `claude plugin test .` before committing, keep scripts bash 3.2 compatible, and log user-facing changes in `CHANGELOG.md` under `## Unreleased`.

When changes are merged to `main` for users, release them as described in the Releasing section of `CONTRIBUTING.md`: bump the version in `.claude-plugin/plugin.json`, date the changelog section, and push a `vX.Y.Z` tag. Without the version bump, installed plugins never see the update.
