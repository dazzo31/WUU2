# Changelog

All notable changes to WUU2 are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Detailed per-release write-ups live in `docs/RELEASE_NOTES_*.md`.

## [Unreleased]

### Added
- GitHub Actions CI workflow (`.github/workflows/ci.yml`) running PowerShell 5.1 syntax checks, `PSScriptAnalyzer`, `Scripts\Validate-Release.ps1`, headless test suites (`Scripts\Invoke-TestSuites.ps1`), and a packaging smoke test.
- Repository governance and hygiene files: `SECURITY.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, `.gitattributes`, `.editorconfig`, `PSScriptAnalyzerSettings.psd1`, and GitHub issue/PR templates.
- GitHub Sponsors and Buy Me a Coffee funding configuration (`.github/FUNDING.yml`).

### Changed
- Decoupled GUI projection (`src\Wuu.Gui.psm1`), fenced all state writes (`src\Wuu.State.psm1`), and centralized startup configuration defaults (`src\Wuu.Configuration.psm1`).
- Updated `README.md` and `.github/copilot-instructions.md` to reflect the current `src/`, `ui/`, and `tests/` layout and defaults.

### Removed
- Untracked committed release zip archives from `dist/` (release packages belong on GitHub Releases).

## [1.3.4] - 2026-09-18

### Fixed
- **Auto Download / Auto Install**: Fixed silent no-op where auto-chained operations called `BeginInvoke()` on a busy per-computer runspace; follow-up steps are now queued onto the scheduler so pipelines never collide.
- **Release packaging**: Switched from `Compress-Archive` to `System.IO.Compression.ZipFile` with post-build archive verification.

See [docs/RELEASE_NOTES_v1.3.4.md](docs/RELEASE_NOTES_v1.3.4.md).

## [1.3.1-beta.1 .. 1.3.1-beta.4] - 2026-09-15

### Added
- Timeout state machine with recoverable **Timeout** state, automatic WUA search retries, and a **State** pipeline column.
- Bounded runspace worker pool replacing ad-hoc `Start-Job` calls.
- Fault-tolerant logging written to `%TEMP%\WUU_Debug_*.log` with retry/backoff and silent give-up.

### Changed
- Removed `PsExec` dependency in favor of temporary `SYSTEM` scheduled tasks over DCOM/WMI (`Invoke-WuuRemoteTask`).

See [docs/RELEASE_NOTES_v1.3.1-beta.4.md](docs/RELEASE_NOTES_v1.3.1-beta.4.md).

## [1.3.0-beta.1] - 2026-09-15

### Changed
- Modularized monolithic `WUU.ps1` into `src\*.psm1` modules and `ui\*.xaml` layouts with a thin `WUU.ps1` launcher.

See [docs/RELEASE_NOTES_v1.3.0-beta.1.md](docs/RELEASE_NOTES_v1.3.0-beta.1.md).

## [1.2.1] - 2026-09-14

### Fixed
- Routed both default and alternate credential WMI probes over DCOM CIM sessions (`New-CimSession -Protocol DCOM`) so WinRM is no longer required for update checks.

See [docs/RELEASE_NOTES_v1.2.1.md](docs/RELEASE_NOTES_v1.2.1.md).

## [1.2.0] - 2026-09-10

### Added
- 5-wave phased deployment engine, full automation workflow, WSUS audit tool, encrypted `ComputerList.config`, custom `[pscredential]` support, and resizable auto-fitting grid columns.

See [docs/RELEASE_NOTES_v1.2.0.md](docs/RELEASE_NOTES_v1.2.0.md).
