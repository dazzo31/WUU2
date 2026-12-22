# WUU2 v1.3.5 — Hardened GUI State Fencing, Credential Security & CI/CD

**Stable release.** Ships the decoupled WPF projection layer, operation-identity fenced state writes, DPAPI credential memory hardening, a PowerShell 5.1 module manifest, and automated GitHub Actions CI/Release pipelines.

## Highlights

### Security & Credential Hardening
- **Eliminated plaintext `SecureString` conversion** in `Unprotect-Credential` (`src\Wuu.Credentials.psm1`): DPAPI-decrypted bytes are now decoded directly into a `char[]` buffer, appended into a read-only `System.Security.SecureString`, and both byte/char buffers are zeroed in `finally` — avoiding managed plaintext `System.String` allocation in memory.
- **Security Policy & Private Reporting:** Added `SECURITY.md` documenting WUU2's elevation, DCOM/WMI, temporary `SYSTEM` scheduled task, and credential boundaries, with private vulnerability reporting enabled on GitHub.

### GUI Reliability & State Fencing
- **Decoupled WPF projection (`src\Wuu.Gui.psm1`)** and **fenced state writes (`src\Wuu.State.psm1`)**: all row mutations flow through operation-identity fencing with bound deadlines and phase failure policy (`BlockOnFailure`).
- **Centralized startup configuration (`src\Wuu.Configuration.psm1`)**: `EnableDebugLogging` now defaults to `$false` (override with `$env:WUU_DEBUG = '1'`).
- **PSScriptAnalyzer cleanup:** Fixed all 15 `PSPossibleIncorrectComparisonWithNull` comparisons in `src\Wuu.Core.psm1` and removed unused variable assignments in `src\Wuu.State.psm1` and `src\Wuu.WindowsUpdate.psm1`.

### Packaging, CI/CD & Repository Governance
- Added PowerShell 5.1 module manifest (`src\Wuu.psd1`).
- Added automated GitHub Actions **CI** (`.github/workflows/ci.yml`: syntax check, `PSScriptAnalyzer`, `Validate-Release.ps1`, all 21 headless test suites, and packaging leak-guard smoke test on `windows-latest`) and tag-triggered **Release** workflow (`.github/workflows/release.yml` with `.sha256` checksums).
- Added `CHANGELOG.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SUPPORT.md`, `.gitattributes`, `.editorconfig`, Dependabot, and GitHub issue/PR templates.
- Untracked committed `dist/*.zip` binaries and removed obsolete historical working docs.

## Validation
- `Scripts\Validate-Release.ps1`: PASS (all XAML, control wiring, version constant, and operator-data hygiene checks green).
- `Scripts\Invoke-TestSuites.ps1` on elevated `windows-latest` CI: **21 PASS, 0 FAIL, 0 SKIP, 0 TIMEOUT**.
- `PSScriptAnalyzer`: **0 errors**.
- `Test-ModuleManifest src\Wuu.psd1`: PASS (`v1.3.5`, PowerShell 5.1).
