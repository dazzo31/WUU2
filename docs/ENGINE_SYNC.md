# WUU2 / WUU2-CLI Shared-Engine Governance

`WUU2` (WPF GUI Edition) and `WUU2-CLI` (Console/Automation Edition) are maintained as independent repositories that share a common PowerShell 5.1 engine core. This document records the module boundary and the sync checklist used to prevent silent drift between editions.

## Module Ownership Map

| Module | Shared with `WUU2-CLI` | Notes |
| :--- | :---: | :--- |
| `src/Wuu.Logging.psm1` | Yes | Shared `Get-WuuWorkerLogAppender` single retry factory |
| `src/Wuu.State.psm1` | Yes | Authoritative row contract, store, locking, and fencing funnel |
| `src/Wuu.Models.psm1` | Yes | Shared error suggestions and model helpers |
| `src/Wuu.Configuration.psm1` | Adapted | Same structure; each edition keeps its own version literal and defaults |
| `src/Wuu.Audit.psm1` | Yes | Concurrency-safe SHA-256 hash-chained JSONL audit trail + anchoring |
| `src/Wuu.Result.psm1` | Yes | Canonical command result schema and JSON serializer |
| `src/Wuu.Reporting.psm1` | Yes | Read-only compliance reporting engine (standalone fallback when `Wuu.Presentation` absent) |
| `src/Wuu.Remote.psm1` | Yes | DCOM/WMI bounded helpers and temporary `SYSTEM` scheduled-task runner |
| `src/Wuu.Network.psm1` | Yes | Connectivity and latency helpers |
| `src/Wuu.Credentials.psm1` | Adapted | Shared DPAPI/AES/no-fallback contract; GUI adds WPF dialogs |
| `src/Wuu.Workers.psm1` | Yes | Bounded runspace pool, diagnostics, starvation, compatibility, bounded teardown |
| `src/Wuu.WindowsUpdate.psm1` | Adapted | Shared runspace admission/epoch/no-fallback resolver; GUI injects WPF projection helpers |
| `src/Wuu.Scheduler.psm1` | Yes | Scheduler tick, retry promotion, worker helper surface inspection |
| `src/Wuu.Gui.psm1` | GUI only | WPF view-row projection adapter |
| `src/Wuu.ActiveDirectory.psm1` | GUI only | Domain join, LDAP, and OU selector diagnostics |
| `src/Wuu.FileImport.psm1` | GUI only | CSV/TXT computer list parsing and deduplication |
| `src/Wuu.Core.psm1` | GUI only | WPF application bootstrap, event wiring, and lifecycle |

## Sync Checklist (When Porting Engine Changes Between Editions)

1. **Preserve edition boundaries:** Never overwrite `$global:WuuVersion`, `src/Wuu.psd1`, or GUI-only WPF helpers (`Wuu.Gui`, `Close-WuuBoundedTeardown`) from `WUU2-CLI`.
2. **Keep Windows PowerShell 5.1 compatibility:** No PS 7-only syntax (`??`, `&&`, 3-arg `Join-Path`); keep UTF-8 BOM on files with non-ASCII characters.
3. **Run the full verification gate:**
   ```powershell
   powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Scripts\Validate-Release.ps1
   powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Scripts\Invoke-TestSuites.ps1
   ```
4. **Verify silent-catch policy & PSScriptAnalyzer:** `Scripts\Validate-Release.ps1` enforces `Scripts\Wuu.CatchAudit.ps1` automatically, and `.github/workflows/ci.yml` enforces `PSScriptAnalyzer` 0 errors.
