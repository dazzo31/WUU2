# WUU2 v1.3.6 — Reliability, Credential Determinism & Silent-Catch Policy

**Stable release.** Closes real credential-fallback, config-persistence, and store-scoping defects uncovered by porting key regression harnesses from `WUU2-CLI`, and enforces an automated silent-catch policy across `src/*.psm1`.

## Fixed

- **Worker runspace no-fallback credential enforcement (`src\Wuu.WindowsUpdate.psm1`):** Replaced the legacy silent fallback to default credentials inside `GetRemoteCredentialsScript` with deterministic custom-credential verification that throws loudly (`No fallback is attempted`) on failure and enforces the local-machine rule.
- **Encrypted config credential identity persistence (`src\Wuu.Credentials.psm1` & `src\Wuu.Core.psm1`):** `Save-ComputerListConfig` now writes `Get-WuuCredentialStateSignature` (`Enabled`, `UserName`, `Mode`, zero secrets) instead of the stale empty `$global:CredentialConfig.Username`, and `$eventLoadConfig` now checks `Test-WuuCredentialStateMatches` and surfaces a `CREDENTIAL MODE DIFFERS` warning to the operator on mismatch.
- **Explicit store scoping on operation claim (`src\Wuu.WindowsUpdate.psm1`):** `Start-UpdateCheckJob` now passes `-Store $stateStore` to `Update-WuuOperationState` so scheduler ticks and tests using an explicit context store never fall back to a stale `$global:stateStore`.
- **Silent-catch policy (`Scripts\Wuu.CatchAudit.ps1`):** Audited and documented all 20 previously unjustified silent catches in `src/` and wired the policy into `Scripts\Validate-Release.ps1`.

## Added Tests (21 → 26 Headless Suites)

- `tests\Test-SilentCatchPolicy.ps1` — enforces zero unjustified silent catches across `src/*.psm1`.
- `tests\Test-ComputerListPersistence.ps1` — encrypted `ComputerList.config` round-trip (phases, 200-host fleet, wrong password, corrupted/missing files, zero transient runtime fields).
- `tests\Test-CredentialPropagation.ps1` — end-to-end and mocked credential probe failure, no-fallback, identity-only persistence, and load-mismatch surfacing.
- `tests\Test-ConcurrencyCap.ps1` — global `MaxConcurrentJobs` enforcement at both direct submission and scheduler tick paths.
- `tests\Test-ComputerBusy.ps1` — per-computer busy gate and pipeline contention safety.
- Extended `tests\Test-RemoteHelpers.ps1` with non-timeout probe failure verification (`NoSuchClass_RemoteHelpersTest`).
