# WUU2

[![CI](https://github.com/dazzo31/WUU2/actions/workflows/ci.yml/badge.svg)](https://github.com/dazzo31/WUU2/actions/workflows/ci.yml)
[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor-GitHub%20Sponsors-ea4aaa?style=flat&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/dazzo31)
[![Buy Me A Coffee](https://img.shields.io/badge/Buy%20Me%20A%20Coffee-dazzo31-orange?style=flat&logo=buymeacoffee&logoColor=white)](https://buymeacoffee.com/dazzo31)

Windows Update Utility (WUU) — GUI tool for checking/downloading/installing Windows Updates on remote machines.

This repo is a consolidated/fixed version of the original Windows Update Utility by Tyler Siegrist (PoshPAIG/TechNet) with additional reliability and compatibility improvements.

## How this fork differs from the original

The original WUU (Tyler Siegrist, 2016) is a WPF script whose remote checks can hang the UI indefinitely and which only ever used the current user's domain credentials. This fork keeps the same UI and workflow, but adds substantial new capability and rebuilds the concurrency, transport, and credential layers. Full detail in `docs/`.

### New features (not in the original)

- **Phased deployment** — assign computers to up to 5 deployment phases (Action menu or right-click > *Assign Phase*). A phase's checks don't start until every computer in the previous phase is fully patched and reboot-clean, so you can wave updates across an estate instead of hitting everything at once. Errored/timed-out hosts never block later phases, and phase assignments persist in saved computer lists.
- **Full automation workflow** — the original only offered auto-reboot after install. New *Auto-download* and *Auto-install* checkboxes enable the complete pipeline per computer: check → download → install → reboot (if required) → re-check.
- **WSUS audit** — right-click any computer to compare WSUS-assigned updates against the standard Windows Update count, with download states, WSUS server detection, and reboot status (uses `Scripts\Audit-WSUSUpdates.ps1`).
- **Custom remote credentials** — configure alternate credentials (username/domain/password dialog) for WMI/DCOM queries against non-domain or restricted hosts, with a per-computer credential cache to avoid repeated prompts. Credentials are held as `SecureString` end-to-end.
- **Encrypted computer-list configs** — save and load computer lists (including phase assignments) protected by a password-derived AES key, replacing the original's plain-text export.
- **Clipboard list management** — copy full computer details or just status messages; paste a list of computer names straight from the clipboard into the grid.
- **Active Directory diagnostics** — built-in AD connectivity test (domain join, LDAP, computer search, prerequisites) with actionable results when the AD import fails.
- **Performance monitoring & job throttling** — CPU/memory/latency thresholds warn before operating on overloaded systems; concurrent update checks are capped (default 10, configurable) so large estates stay responsive.
- **Resizable, auto-fitting columns** — drag any column grip; the header always spans the window, user-dragged widths are respected, and columns can't be dragged to zero width.
- **Operator tooling** — stuck-process killer (`Kill-WUU-Processes.ps1`), a release validation script (`Scripts\Validate-Release.ps1`), and headless regression harnesses (`tests\Test-*.ps1`, run via `Scripts\Invoke-TestSuites.ps1`).

### Reliability & platform improvements

| Area | Original | This fork |
|------|----------|-----------|
| **GUI responsiveness** | UI could freeze permanently at "Validating connectivity..." — a worker runspace blocked inside `Dispatcher.Invoke` deadlocks against the UI thread when the dispatcher action uses pipeline cmdlets bound to that busy runspace | Dispatcher actions use only PowerShell language constructs (`foreach`/property sets); worker helpers are injected as *unbound* scriptblocks; regression-tested (headless deadlock harnesses in `tests\Test-*.ps1`) |
| **Hang protection** | Unbounded remote calls (WMI, service queries, update search) could stall a job forever, starving the job throttle | Every remote call is wrapped with a hard timeout (`Invoke-CimWithTimeout`, `Invoke-ServiceWithTimeout`, `Invoke-RemoteComWithTimeout`); stuck jobs are stopped after 10 minutes and greyed out |
| **WMI transport** | `Get-WmiObject -ComputerName` (DCOM) — worked without WinRM | **DCOM CIM sessions for both credential paths** (v1.2.1): default-credential probes were briefly routed over WinRM/WSMAN in the enhanced branch, which misreported WMI-reachable hosts as timeouts; now both paths use `New-CimSession -Protocol DCOM`, matching legacy behavior — **no WinRM listener required for update checks** |
| **Service pre-flight** | None | Best-effort `wuauserv` status check/auto-start that *cannot* abort the update check (it's demand-start; the COM search starts it when needed) |
| **Credential safety** | Plain-string password handling in places | All credential parameters typed `[pscredential]`; PS 5.1 `Get-CimInstance` has no `-Credential` parameter — alternate credentials flow through DCOM `New-CimSession` |
| **Maintainability** | Duplicate variable names silently shadowing live code (`$RemoveEntry`, `$GetErrors`) | Duplicates removed; runspace-scoped helper injection documented; `Scripts\Validate-Release.ps1` gates releases |

### Drawbacks / trade-offs

- **Elevation + STA required** — same as the original; the tool is admin-only by design.
- **WinRM is still used by the service *actions*** — the Start/Stop/Restart `wuauserv` menu items and RPC auto-recovery go through `Invoke-Command` (PS7-compatible remoting). *Update checks themselves are WinRM-free*; only those optional actions need a WinRM listener.
- **Download/install run as a temporary SYSTEM scheduled task on the target** (no PsExec). The task is created over the same DCOM/WMI connection used for update checks, reports per-update progress through `HKLM\SOFTWARE\WUU2\Jobs`, and is removed when it finishes. Requires Windows 8 / Server 2012 or later on the target (Task Scheduler WMI provider); Windows 7 targets are not supported for download/install.
- **Debug logging is off by default** (`$global:EnableDebugLogging = $false` in `src\Wuu.Configuration.psm1`) to avoid log overhead. Set `$env:WUU_DEBUG = '1'` before launching to write diagnostic logs to `%TEMP%\WUU_Debug_*.log`.
- **Heavier failure paths** — retry logic with 5-second backoffs and bounded timeouts means a genuinely unreachable host takes longer to report than the original's fast fail (in exchange for never hanging).
- **The update search must run in-process** — WUA COM objects can't be serialized across a `Start-Job` boundary (deserialized update collections can't be downloaded/installed), so search concurrency is bounded by design.
- **MSRT not counted** — a WUA API limitation; Windows Settings may show one more update than WUU when a Malicious Software Removal Tool release is pending.
- **PS 7 support is best-effort** — WPF/AD assemblies may be limited depending on the PowerShell 7 install; Windows PowerShell 5.1 remains the recommended host.

## Prerequisites

- Windows PowerShell 5.1 (recommended for best WPF compatibility). PowerShell 7+ may work but WPF/AD features can be more limited depending on system components.
- Run as Administrator (required for full functionality).
- PowerShell must run in STA mode (required for WPF): `powershell.exe -STA`.
- Target computers: admin rights for the account running WUU (or the configured custom credentials), and WMI/DCOM reachable through the firewall. No PsExec, SMB admin share, or WinRM listener is needed for check/download/install.

## Run

From an elevated PowerShell prompt in the repo folder:

```powershell
# Modern Slate Dark WPF GUI (recommended)
.\Start-WuuGui.cmd

# Or launch directly in PowerShell 5.1 STA:
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Scripts\Start-WuuGui.ps1

# Classic WPF GUI:
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\WUU.ps1
```

## Key files

- `WUU.ps1` — thin launcher entry point
- `src\*.psm1` — modular application logic (`Wuu.Core`, `Wuu.State`, `Wuu.Configuration`, `Wuu.Audit`, `Wuu.Result`, `Wuu.Reporting`, `Wuu.Scheduler`, `Wuu.Gui`, `Wuu.ActiveDirectory`, `Wuu.FileImport`, `Wuu.Remote`, `Wuu.WindowsUpdate`, `Wuu.Workers`, `Wuu.Credentials`, `Wuu.Network`, `Wuu.Models`, `Wuu.Logging`) + `src\Wuu.psd1` manifest
- `ui\MainWindow.xaml` — main UI layout
- `ui\OUSelector.xaml` — OU picker UI
- `ui\CredentialDialog.xaml` — custom credential dialog layout
- `Scripts\` — remote patch scripts (`Download-Patches.ps1`, `Install-Patches.ps1`, `Audit-WSUSUpdates.ps1`), release validation, test runner, and packager
- `tests\` — headless regression test suites (`Test-*.ps1`)
- `ComputerList.config` — encrypted saved computer lists (local operator data; ignored by Git and excluded from release zips)

## Testing & validation

```powershell
# Validate XAML loading, control wiring, version constant, and repo hygiene
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Scripts\Validate-Release.ps1

# Run all headless regression test suites
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Scripts\Invoke-TestSuites.ps1
```

## Packaging (zip)

Use `Scripts\Package-WUU2.ps1` to generate a zip containing the runnable files + docs. The packager includes a fail-closed guard that refuses to ship operator data (`ComputerList.config`, debug logs, or snapshot backups).

## Security, Changelog & Contributing

- **Security:** See [SECURITY.md](SECURITY.md) for the remote execution security model, credential handling, and private vulnerability reporting.
- **Changelog:** See [CHANGELOG.md](CHANGELOG.md) (and `docs/RELEASE_NOTES_*.md` for detailed release notes).
- **Contributing:** See [CONTRIBUTING.md](CONTRIBUTING.md) for Windows PowerShell 5.1 coding rules and PR verification steps.

## Support & Sponsorship

If WUU2 has saved your fleet time or helped automate patch management across your environment, consider supporting ongoing development:

[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor%20on%20GitHub-ea4aaa?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/dazzo31)
[![Buy Me A Coffee](https://img.shields.io/badge/Buy%20Me%20A%20Coffee-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/dazzo31)

---

## License and Provenance

MIT - see [LICENSE](LICENSE) and [NOTICE](NOTICE).

This project is an evolution of open-source PowerShell patch management utilities:
- **PoshPAIG** (2011–2014) by **Boe Prox** ([GitHub](https://github.com/proxb/PoshPAIG) / CodePlex)
- **Windows Update Utility / WUU** (2016) by **Tyler Siegrist** ([TechNet](https://gallery.technet.microsoft.com/scriptcenter/Windows-Update-Utility-WUU-1d72e520) / [GitHub](https://github.com/HashGambit97/WindowsUpdateUtility))
- **WUU2** (2018) by **HanSolo71** with forum fixes by **Phaere** ([GitHub](https://github.com/HanSolo71/WUU2))
- **WUU2 (GUI Edition)** (2025–2026) by **dazzo31**

For the detailed lineage, architectural evolution, and code ancestry, see [docs/PROVENANCE.md](docs/PROVENANCE.md).

The console/CLI edition of this project lives at <https://github.com/dazzo31/WUU2-CLI>.
