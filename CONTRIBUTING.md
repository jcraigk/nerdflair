# Contributing

## Development

The statusline runs under macOS `/bin/bash` 3.2, so avoid associative arrays and other bash 4+ features.

Run both test suites before every commit:

```
bash tests/test-nerdflair.sh
claude plugin test .
```

The first covers the bash scripts. It runs several tests at a time; pass part of a name to run only matching tests (`bash tests/test-nerdflair.sh bell theme`), or set `JOBS=1` to run them one by one. The second runs the function hooks in `hooks/register.tsx` against Claude Code's test kit (`tests/*.test.ts`); `claude plugin validate .` also type-checks them.

Add user-facing changes to `CHANGELOG.md` under `## Unreleased`.


## Releasing

Installed copies only update when the version in `.claude-plugin/plugin.json` changes, so every release that users should receive needs a version bump.

1. Pick the new version using [semver](https://semver.org): patch for fixes, minor for new features or changed behavior, major for changes that break existing settings.
2. Set `"version"` in `.claude-plugin/plugin.json`.
3. In `CHANGELOG.md`, rename `## Unreleased` to `## X.Y.Z — YYYY-MM-DD`.
4. Run the tests, commit, and push to `main`.
5. Tag the release commit and push the tag:

   ```
   git tag -a vX.Y.Z -m "NerdFlair X.Y.Z"
   git push origin vX.Y.Z
   ```

Users then get the update with `/plugin marketplace update nerdflair` or the next automatic marketplace refresh.
