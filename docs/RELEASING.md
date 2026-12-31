# Releases

## Normal workflow

1. Use conventional PR titles and squash merges into `main`: `fix:` and `perf:`
   create patch releases, `feat:` creates minor releases, and `feat!:` or a
   `BREAKING CHANGE:` footer creates a major release. Documentation and CI-only
   changes do not normally create releases.
2. The release workflow maintains one release PR with `CHANGELOG.md`,
   `version.txt`, the release manifest, and the annotated indicator metadata.
3. Review and merge that PR when ready to release.
4. The same workflow creates a draft pinned to the merged source commit, builds
   on the repository's self-hosted Windows runner, and uploads `Popit.ex5`, its SHA-256
   checksum, and `build-info.json`.
5. The draft is published only after compilation and asset verification succeed.

The initial release is `v1.0.0`. Future tags use SemVer, for example
`v1.0.1`. MT5's version field uses major/minor; the description includes the full
release version so patch releases can be identified in the terminal.

CI also compiles normal PRs and pushes to `main`. Build artifacts and compiler
logs remain available on the workflow run. A successful compile does not replace
visual testing in MT5.

## Credentials and permissions

The workflows use the built-in `GITHUB_TOKEN`; no personal token, broker login,
or personal access token is required. The repository setting that permits Actions
to create pull requests must stay enabled. The bot does not approve or merge PRs.
GitHub may require approval before running checks on a PR created with the
built-in token. This does not prevent the post-merge release build from running.

Draft creation, compilation, and publication stay in one workflow so release
publishing does not depend on another workflow being triggered by a bot event.

## Compiler provisioning

Jobs use the labels `self-hosted`, `Windows`, `X64`, and `popit`. The
repository-specific runner is installed at `C:\PopitRunner\agent` on
`DESKTOP-T4QIN4H` and runs as a delayed-auto-start Windows service under
`NT AUTHORITY\NETWORK SERVICE`. Git is installed under `C:\PopitRunner\tools\git`.

`scripts/Resolve-MetaTrader.ps1` uses an isolated compiler and header copy at
`C:\PopitRunner\toolchain`. Builds do not start, stop, or update the VM's
installed trading terminal. The initial compiler version is `5.0.0.6410`.
Compiler and shared calculation-core hashes are recorded in `build-info.json`.

The VM must stay online and connected to GitHub. It needs no inbound connection
from GitHub. Tailscale/SSH is used only for administration. Pull requests from
forks are excluded from builds on this persistent runner; keep runner access
limited to trusted code and repository collaborators.

The initial Popit runner was provisioned with `scripts/Setup-Runner.ps1`, executed
elevated on the VM with a short-lived repository registration token supplied in
`POPIT_RUNNER_TOKEN`. It copies the existing Candlestix runner distribution and
compiler into Popit's own directories without copying runner credentials or
working directories. The two repositories use separate services and workspaces.

## Retry a failed release build

An unsuccessful build leaves the release as a draft. Open **Actions → Release
Popit → Run workflow**, choose `main`, and enter the existing draft tag in
`release_tag`. The retry checks out the draft's exact source commit and replaces
only that draft's build assets. It never rebuilds a published release.

If fixing the failure requires source changes, keep the failed draft unpublished
and prepare a corrected release rather than changing a published tag.

## Local build

With MetaTrader installed, run PowerShell:

```powershell
./scripts/Build-Indicator.ps1 `
  -MetaEditorPath 'C:\Path\To\metaeditor64.exe' `
  -IncludeRoot 'C:\Path\To\MQL5'
```

Outputs go to ignored `artifacts/`. The script checks version consistency, the
actual compiler summary, and a newly generated nonempty binary. It accepts only
zero errors and zero warnings and leaves the chart's installed indicator alone.
