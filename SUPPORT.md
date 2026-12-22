# Support

Thanks for using WUU2 (GUI Edition). Here is where to go for each kind of help.

## I found a bug

Open an issue using the **Bug Report** template:
<https://github.com/dazzo31/WUU2/issues/new/choose>

Please include your local Windows OS and PowerShell version (`$PSVersionTable.PSVersion`), target Windows OS version, whether the session was elevated and `-STA`, and sanitized excerpts from `%TEMP%\WUU_Debug_*.log` (enable via `$env:WUU_DEBUG = '1'` before launch). Redact hostnames, domains, usernames, and secrets.

## I want a feature

Open an issue using the **Feature Request** template and describe the operational problem you want to solve.

## I found a security vulnerability

**Do not open a public issue.** Follow [SECURITY.md](SECURITY.md) and use [GitHub Security Advisories](https://github.com/dazzo31/WUU2/security/advisories/new).

## I want to contribute code

Read [CONTRIBUTING.md](CONTRIBUTING.md). It covers the Windows PowerShell 5.1 target, UTF-8 BOM requirement, `Scripts\Validate-Release.ps1`, `Scripts\Invoke-TestSuites.ps1`, and the pull-request checklist.

## Before asking — quick self-checks

- **Run elevated and in STA mode.** Most startup/UI issues come from running without Administrator privileges or without `-STA`:
  ```powershell
  powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\WUU.ps1
  ```
- **Enable debug logging for diagnostics.** Debug logging is off by default (`src\Wuu.Configuration.psm1`). Run `$env:WUU_DEBUG = '1'` in the same shell before launching `WUU.ps1`, then inspect `%TEMP%\WUU_Debug_*.log`.
- **Check DCOM/WMI reachability.** Update checks and remote download/install use DCOM/WMI (no PsExec or SMB admin share required). Optional service Start/Stop/Restart actions use WinRM (`Invoke-Command`).

## Documentation

| Topic | Document |
| --- | --- |
| Overview, prerequisites, usage | [README.md](README.md) |
| Security model & reporting | [SECURITY.md](SECURITY.md) |
| Release history | [CHANGELOG.md](CHANGELOG.md) |
| WSUS audit feature | [docs/WSUS_AUDIT_TOOL.md](docs/WSUS_AUDIT_TOOL.md) |
| Lineage & attribution | [docs/PROVENANCE.md](docs/PROVENANCE.md) |
| Contributing & testing | [CONTRIBUTING.md](CONTRIBUTING.md) |

## Code of Conduct

Participation in this project is covered by the [Code of Conduct](CODE_OF_CONDUCT.md).
