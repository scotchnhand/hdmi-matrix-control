# Development guide

## Repo layout

```
hdmi-matrix-ui/      Local web app (Python stdlib backend + PWA frontend)
ha-hdmi-matrix/       Home Assistant custom integration
ios-app/              Native SwiftUI app + MatrixKit Swift package
docs/                 This file, PROTOCOL.md, ROADMAP.md, ios-guide/
.github/              CI workflows, issue/PR templates, Dependabot config
pyproject.toml        Shared ruff config (repo-wide)
```

Each subproject is independently runnable and independently tested — see
their own READMEs ([hdmi-matrix-ui](../hdmi-matrix-ui/README.md),
[ha-hdmi-matrix](../ha-hdmi-matrix/README.md),
[ios-app](../ios-app/README.md)) for how to run them.

## Setup

```bash
git clone <this repo>
cd matrix

# Per subproject you're working on:
cd hdmi-matrix-ui/backend && pip install -r requirements-dev.txt
cd ../../ha-hdmi-matrix && pip install -r requirements-dev.txt   # Python 3.14.2+
```

The HA integration's dev requirements pull in
`pytest-homeassistant-custom-component`, which pins Home Assistant itself
and needs the same Python as current HA (3.14.2+). Use a separate venv for it
(`python3.14 -m venv .venv`) — its plugin also blocks sockets, so don't run
the web app's server tests from that venv.

No runtime dependencies anywhere (`hdmi-matrix-ui/backend` is pure stdlib
on purpose); `requirements-dev.txt` is test/lint tooling only.

## Running tests

```bash
# From either subproject directory:
pytest tests/ -v
pytest tests/ --cov=. --cov-report=term-missing   # with coverage

# Lint (whole repo, from the root):
ruff check .
ruff check --fix .   # auto-fix what's fixable
```

Tests never touch the real matrix or a real Home Assistant instance:

- `hdmi-matrix-ui/backend/tests/test_matrix_client.py` — protocol parsing
  and command validation, against real captured device responses, with
  `MatrixClient._request` mocked out
- `hdmi-matrix-ui/backend/tests/test_server.py` — runs the actual stdlib
  HTTP server in a background thread against `mock_client.MockMatrixClient`
  and drives it over real HTTP
- `ha-hdmi-matrix/tests/test_matrix_client.py` — same protocol-layer
  coverage for that copy of the client
- `tests/test_protocol_fixtures.py` (both subprojects) and MatrixKit's
  `ProtocolFixtureTests.swift` — run the shared cases in
  [`docs/protocol-fixtures.json`](protocol-fixtures.json) against all three
  protocol clients, so the Python and Swift clients can't drift apart
- `ha-hdmi-matrix/tests/test_config_flow.py` / `test_entities.py` — run the
  integration inside a real in-process Home Assistant (config flow, every
  entity and command, poll failures) with the client replaced by
  `FakeMatrixClient` from `tests/conftest.py`

### iOS app

Needs a Mac with Xcode 26+.

```bash
cd ios-app/MatrixKit && swift test            # protocol client, no simulator
cd ios-app && xcodebuild test -project HDMIMatrix.xcodeproj -scheme HDMIMatrix \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'   # UI tests
```

- `ios-app/MatrixKit/Tests/` — the Swift protocol client against the
  same captured device responses as the Python suites, plus request
  serialization, host normalization, and error classification
- `ios-app/HDMIMatrixUITests/` — XCUITests that drive every screen
  against the demo matrix. `testWalkthrough` and
  `testHolidayThemeIsOptIn` also produce the [user guide](ios-guide/README.md)'s
  screenshots; if you change the UI, re-run
  `ios-app/scripts/capture_screenshots.sh` and commit the images.

CI runs both (`ios-unit` and `ios-ui` jobs) on every PR, and attaches the
UI screenshots as an `ios-ui-screenshots` artifact so reviewers
can see UI changes without building the app.

If you're testing against the **real hardware**, read the "known hardware
quirk" note in [docs/PROTOCOL.md](PROTOCOL.md) first — it can lock up
under rapid requests, and a power cycle is the recovery.

## Branches

The repo is trunk-based: **`main`** is the only long-lived branch and
the default. It should always be releasable.

- Every change goes on a short-lived branch off `main`, named
  `<type>/<short-description>` (`feat/`, `fix/`, `docs/`, `chore/`,
  `refactor/`, `ci/`, `test/`), and comes back through a PR. Aim to merge
  within a few days; split anything bigger, or land it disabled.
- `main` is protected: no direct pushes, force-pushes or deletion, and a
  PR needs green CI to merge.
- PRs are squash-merged, and the branch is deleted automatically after
  the merge.
- Dependabot opens its PRs against `main`.

Releases don't need their own branch. release-please's release PR (see
[Releases](#releases)) is the point where you decide to ship.

## Making a change

1. Branch off `main`:
   `git switch main && git pull && git switch -c <type>/<short-description>` (e.g.
   `fix/edid-select-reverts-on-error`, `feat/multi-matrix-support`).
2. If you touch `matrix_client.py`, **update both copies**
   (`hdmi-matrix-ui/backend/` and
   `ha-hdmi-matrix/custom_components/hdmi_matrix/`) — CI's
   `protocol-consistency` job fails the build otherwise. See
   [ROADMAP.md](ROADMAP.md) for the plan to stop needing two copies.
   Protocol behavior changes start in
   [`docs/protocol-fixtures.json`](protocol-fixtures.json): add the case
   there, and the Python and Swift (`MatrixKit`) clients must both pass it.
3. Add/update tests for the change. A bug fix should come with a test
   that fails without the fix.
4. `ruff check .` and `pytest tests/ -v` in whatever subproject(s) you
   touched; for `ios-app/`, `swift test` and the UI tests (see above).
5. If this closes or adds a planned item, update
   [ROADMAP.md](ROADMAP.md) in the same PR.
6. Open a PR against `main` with a Conventional Commit title (see
   below) — the template will prompt for what changed, why, and how it
   was tested.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <short summary>

<body, if the summary needs more context>
```

- `type`: `feat`, `fix`, `docs`, `test`, `refactor`, `chore`, `ci`
- `scope` (optional): `web-app`, `ha-integration`, `protocol`, `ci`, `docs`

Examples:

```
fix(web-app): revert EDID select on failed request

feat(ha-integration): add reboot button entity

docs(protocol): document the audio_set dec= field name mismatch
```

Keep the summary line imperative and under ~72 characters; put the "why"
in the body if it's not obvious from the summary alone.

## Releases

The repo has a single version shared by the HA integration and the web
app. It lives in `.release-please-manifest.json`, `version.txt`, the HA
`manifest.json` and `hdmi-matrix-ui/backend/version.py`, and CI's
`version-consistency` job fails if they disagree. Don't edit these files
by hand.

[release-please](https://github.com/googleapis/release-please) runs from
`.github/workflows/release.yml` on every push to `main`:

1. Merge feature PRs into `main` as usual.
2. release-please opens (or updates) a **release PR** against `main`. The
   PR bumps the version from the Conventional Commits since the last
   release (`fix:` → patch, `feat:` → minor, `feat!:` or a
   `BREAKING CHANGE:` footer → major) and updates `CHANGELOG.md`.
3. Merge the release PR. That tags `vX.Y.Z`, publishes the GitHub
   Release, and then:
   - attaches `hdmi_matrix.zip`, which HACS installs from via `hacs.json`;
   - pushes `ghcr.io/scotchnhand/hdmi-matrix-control` tagged `X.Y.Z`,
     `X.Y` and `latest`, for amd64 and arm64.

Because squash merges use the PR title as the commit message, PR titles
need to follow Conventional Commits too; the `PR title` workflow checks
this. Only those commit messages decide the next version.

The release PR is opened with the workflow's `GITHUB_TOKEN`, so CI
doesn't run on it automatically, and `main`'s required checks never
report. It's a version-only change, so merge it with the admin bypass
("Merge without waiting for requirements"), or push an empty commit to
its branch if you want checks on it first.

The iOS app's `MARKETING_VERSION` isn't managed by release-please yet.

## Filing bugs / feature requests

Use the issue templates (Issues → New Issue) — they ask for the one or
two things that make a matrix-protocol bug report actually actionable
(which component, matrix firmware version, logs). "Questions /
discussion" has its own link in the template picker for anything that
isn't yet a concrete bug or request.
