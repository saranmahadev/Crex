# How we build Crex

Design it, describe it, prove it, build it. One small slice at a time.

## The loop

| Step | Output | Commit |
|---|---|---|
| 1. Design | Screens agreed, saved in `specs/design/` | `design(scope): ...` |
| 2. Spec | Numbered criteria in `specs/features/` | `spec(scope): ...` |
| 3. Prove | Tests named after the criteria, failing | `test(scope): ...` |
| 4. Build | The least code that makes them pass | `feat(scope): ...` |
| 5. Gate | `scripts/gate.sh` passes | |
| 6. Push | | |

If code has to differ from a spec or design, change that first. They never disagree.

## Criteria

`AUTH-1`, `AUTH-2`, ... in one file per feature.

- `[x]` proven by an automated test that names the ID
- `[ ]` planned
- `[?]` built, but only a live server or a real device can prove it

## Gate

`scripts/gate.sh` is the one list of checks. It runs locally before every push.

1. Format
2. Analyze, with no issues
3. Tests
4. Every `[x]` criterion has a test
5. The Android app asks for no permission outside the allow-list
6. Database rules, against a throwaway PostgreSQL (skipped with a warning if none is installed)

A phase closes when its gate passes, a debug APK builds, `ROADMAP.md` and `CHANGELOG.md` are updated and every `[?]` is listed.

## Git

- Work on a branch. `master` is reached through a pull request, after the gate passes.
- Conventional commits: `type(scope): summary`, 72 characters or fewer.
- A `test:` commit may fail. Every `feat:` commit passes the gate.
- Never commit keys or `.env` files.

## Automation

GitHub Actions deploys the web site, and builds a release when asked: see `docs/RELEASE.md`. Checks on every push wait until releases are stable.

## Decisions

Anything that is costly to reverse gets a short note in `specs/decisions/`.
