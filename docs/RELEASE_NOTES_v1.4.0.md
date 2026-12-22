# WUU2 v1.4.0 — Dedicated Scheduler Module, Worker Pool Uplift & Log Appender Deduplication

**Minor release.** Extracts a dedicated `src\Wuu.Scheduler.psm1` module, fixes worker-pool capacity starvation (`MaxPoolSize` raised from 8 → 10 to match `MaxConcurrentJobs`), adds worker-pool diagnostics/starvation/compatibility telemetry, and consolidates all 4 copies of the fault-tolerant log appender into one factory.

## Added

- **`src\Wuu.Scheduler.psm1`:** Dedicated scheduler module owning `Start-PendingUpdateCheck`, `Initialize-WuuSchedulerContext`, `Add-WuuWorkerHelper`, and worker runspace surface inspection (`Test-WuuWorkerHelperSurface`, `Test-WuuWorkerVariableDefined`, `Test-WuuWorkerVariableState`).
- **Worker pool telemetry (`src\Wuu.Workers.psm1`):** Added `Get-WuuWorkerPoolCapacity`, `Get-WuuWorkerPoolDiagnostics`, `Test-WuuWorkerPoolStarved`, and `Test-PoolCompatibility`.
- **Single log-appender factory (`src\Wuu.Logging.psm1`):** Added `Get-WuuWorkerLogAppender`; `Write-WuuLogEntry`, per-computer worker runspaces, and the cleanup runspace all delegate to this single implementation.
- **4 new headless test suites (26 → 30 total):** `Test-SchedulerModule.ps1`, `Test-SchedulerRefusal.ps1`, `Test-PoolDiagnostics.ps1`, and `Test-PoolCompatibility.ps1`.

## Fixed

- **Worker pool starvation mismatch:** Raised `MaxPoolSize` from `8` to `10` so `MaxPoolSize >= MaxConcurrentJobs` (10) holds and admitted operations can no longer silently starve waiting for probe slots.
- **Pending/PendingOp preservation on refusal:** `Start-PendingUpdateCheck` now preserves `Pending` and `PendingOp` until `Start-UpdateCheckJob -IgnorePending` accepts submission.
