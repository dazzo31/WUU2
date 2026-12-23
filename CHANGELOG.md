# Changelog

All notable changes to WUU2 are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Detailed per-release write-ups live in `docs/RELEASE_NOTES_*.md`.

## [Unreleased]

## [1.7.0] - 2026-12-23

### Added
- Modern Slate Dark WPF desktop GUI: `gui\MainWindow.xaml`, `Scripts\GuiBackend.ps1` (pure testable backend), `Scripts\Start-WuuGui.ps1` (thin STA background-runspace controller), and silent launcher `Start-WuuGui.cmd`.
- Remote Download/Install (audited via `Wuu.Audit`), WSUS Audit, and Active Directory computer import wired into the modern GUI's **Workflow** and **Fleet** tabs.
- Headless modern GUI verification suite (`tests\Test-ModernGui.ps1`, 37 suites total) and release packaging inclusion (`Scripts\Package-WUU2.ps1`).

### Fixed
- Fixed empty-array parameter binding for `Get-WuuDeploymentReport` when no audit JSONL files exist yet.
- Prevented Windows PowerShell 5.1 UTF-8 mojibake in `gui\MainWindow.xaml` using explicit `-Encoding UTF8` and pure-ASCII XML numeric entities.

See [docs/RELEASE_NOTES_v1.7.0.md](docs/RELEASE_NOTES_v1.7.0.md).

## [1.6.0] - 2026-12-22

### Added
- Extracted `src\Wuu.ActiveDirectory.psm1` (`Test-WuuActiveDirectoryConnectivity`) and `src\Wuu.FileImport.psm1` (`Import-WuuComputerListFile`) out of `src\Wuu.Core.psm1`.
- Added shared-engine governance documentation (`docs\ENGINE_SYNC.md`) mapping `WUU2` and `WUU2-CLI` module boundaries and sync procedures.
- Added `tests\Test-ActiveDirectoryAndImport.ps1` (36 headless test suites total).

See [docs/RELEASE_NOTES_v1.6.0.md](docs/RELEASE_NOTES_v1.6.0.md).

## [1.5.0] - 2026-12-22

### Added
- Transplanted `src\Wuu.Audit.psm1` (concurrency-safe, SHA-256 hash-chained JSONL audit trail with external file & Event Log anchoring), `src\Wuu.Result.psm1`, and `src\Wuu.Reporting.psm1`.
- Added **File → Export Compliance Report...** (`ExportReportMenu`) to `ui\MainWindow.xaml` and `src\Wuu.Core.psm1` supporting CSV, JSON, and Markdown export.
- Added 5 new headless test suites (35 total): `Test-AuditTrail.ps1`, `Test-AuditConcurrency.ps1`, `Test-AuditAnchoring.ps1`, `Test-ResultModel.ps1`, and `Test-Reporting.ps1`.

See [docs/RELEASE_NOTES_v1.5.0.md](docs/RELEASE_NOTES_v1.5.0.md).

## [1.4.0] - 2026-12-22

### Added
- Extracted dedicated `src\Wuu.Scheduler.psm1` (`Start-PendingUpdateCheck`, `Initialize-WuuSchedulerContext`, `Add-WuuWorkerHelper`, `Test-WuuWorkerHelperSurface`).
- Added worker-pool telemetry (`Get-WuuWorkerPoolCapacity`, `Get-WuuWorkerPoolDiagnostics`, `Test-WuuWorkerPoolStarved`, `Test-PoolCompatibility`) to `src\Wuu.Workers.psm1`.
- Consolidated all 4 fault-tolerant log-append retry loops into `Get-WuuWorkerLogAppender` (`src\Wuu.Logging.psm1`).
- Added 4 new headless test suites (30 total): `Test-SchedulerModule.ps1`, `Test-SchedulerRefusal.ps1`, `Test-PoolDiagnostics.ps1`, and `Test-PoolCompatibility.ps1`.

### Fixed
- Raised `MaxPoolSize` from `8` to `10` in `src\Wuu.Workers.psm1` to prevent worker-pool probe starvation under `MaxConcurrentJobs = 10`.
- Preserved `Pending` / `PendingOp` in `Start-PendingUpdateCheck` until `Start-UpdateCheckJob -IgnorePending` confirms admission.

See [docs/RELEASE_NOTES_v1.4.0.md](docs/RELEASE_NOTES_v1.4.0.md).

## [1.3.6] - 2026-12-22

### Fixed
- Eliminated silent fallback to default credentials inside worker runspace `GetRemoteCredentialsScript` (`src\Wuu.WindowsUpdate.psm1`).
- Fixed `Save-ComputerListConfig` to persist identity-only `Get-WuuCredentialStateSignature` and updated `$eventLoadConfig` to warn on credential mode mismatch (`CREDENTIAL MODE DIFFERS`).
- Passed explicit `-Store $stateStore` to `Update-WuuOperationState` in `Start-UpdateCheckJob`.
- Audited and documented all 20 previously unjustified silent catches across `src/*.psm1`.

### Added
- Shared silent-catch policy (`Scripts\Wuu.CatchAudit.ps1`) wired into `Scripts\Validate-Release.ps1`.
- Five new headless regression suites (26 total): `Test-SilentCatchPolicy.ps1`, `Test-ComputerListPersistence.ps1`, `Test-CredentialPropagation.ps1`, `Test-ConcurrencyCap.ps1`, and `Test-ComputerBusy.ps1`, plus non-timeout probe failure coverage in `Test-RemoteHelpers.ps1`.

See [docs/RELEASE_NOTES_v1.3.6.md](docs/RELEASE_NOTES_v1.3.6.md).

## [1.3.5] - 2026-12-22

### Security
- Eliminated `ConvertTo-SecureString -AsPlainText` in `Unprotect-Credential` (`src\Wuu.Credentials.psm1`), building a read-only `SecureString` directly from `char[]` and zeroing byte/char buffers in `finally`.
- Added `SECURITY.md` with private vulnerability reporting and operational security guidance.

### Added
- PowerShell 5.1 module manifest (`src\Wuu.psd1`).
- GitHub Actions CI workflow (`.github/workflows/ci.yml`), automated tag-triggered Release workflow with SHA-256 checksums (`.github/workflows/release.yml`), and Dependabot (`.github/dependabot.yml`).
- Community and repository governance files: `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SUPPORT.md`, `CHANGELOG.md`, `.gitattributes`, `.editorconfig`, `PSScriptAnalyzerSettings.psd1`, and GitHub issue/PR templates.
- GitHub Sponsors and Buy Me a Coffee funding configuration (`.github/FUNDING.yml`).

### Changed
- Decoupled GUI projection (`src\Wuu.Gui.psm1`), fenced all state writes (`src\Wuu.State.psm1`), and centralized startup configuration defaults (`src\Wuu.Configuration.psm1`, with `EnableDebugLogging = $false` by default).
- Fixed all 15 `PSPossibleIncorrectComparisonWithNull` warnings in `src\Wuu.Core.psm1` and unused variable assignments in `src\Wuu.State.psm1` and `src\Wuu.WindowsUpdate.psm1`.
- Updated `README.md` and `.github/copilot-instructions.md` to reflect the current `src/`, `ui/`, and `tests/` layout and defaults.

### Removed
- Untracked committed release zip archives from `dist/` and removed obsolete historical working docs and task JSON dumps.

See [docs/RELEASE_NOTES_v1.3.5.md](docs/RELEASE_NOTES_v1.3.5.md).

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
