# WUU2 v1.6.0 — Modular Extraction (AD & File Import) & Shared-Engine Governance

**Minor release.** Completes the 5-milestone improvement roadmap by extracting Active Directory diagnostics (`src\Wuu.ActiveDirectory.psm1`) and CSV/TXT computer-list import (`src\Wuu.FileImport.psm1`) out of `src\Wuu.Core.psm1`, adding unit test coverage (36 headless suites total), and establishing shared-engine sync governance between `WUU2` and `WUU2-CLI` (`docs\ENGINE_SYNC.md`).

## Added

- **`src\Wuu.ActiveDirectory.psm1`:** Extracted `Test-WuuActiveDirectoryConnectivity` for headlessly testable domain/LDAP/OU-selector diagnostics.
- **`src\Wuu.FileImport.psm1`:** Extracted `Import-WuuComputerListFile` with CSV column auto-detection, explicit column override, delimited TXT parsing, comment/blank-line skipping, and case-insensitive deduplication.
- **`docs\ENGINE_SYNC.md`:** Shared-engine ownership map and sync checklist between `WUU2` (GUI Edition) and `WUU2-CLI`.
- **`tests\Test-ActiveDirectoryAndImport.ps1`:** Unit tests for `Wuu.ActiveDirectory` and `Wuu.FileImport` (36 headless test suites total).
