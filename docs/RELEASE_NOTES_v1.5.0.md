# WUU2 v1.5.0 — Structured Audit Trail, Result Model & Compliance Reporting

**Minor release.** Brings `WUU2` (GUI Edition) to audit and compliance-reporting parity with `WUU2-CLI` by adding tamper-evident SHA-256 hash-chained audit logging (`Wuu.Audit.psm1`), a canonical result model (`Wuu.Result.psm1`), deployment compliance reporting (`Wuu.Reporting.psm1`), and a GUI **Export Compliance Report...** menu item.

## Added

- **`src\Wuu.Audit.psm1`:** Concurrency-safe, SHA-256 hash-chained JSONL audit trail with external file & Windows Event Log anchoring (`Start-WuuAuditSession`, `Write-WuuAuditRecord`, `Invoke-WuuAuditedAction`, `New-WuuAuditAnchor`, `Test-WuuAuditChain`, `Test-WuuAuditAnchor`).
- **`src\Wuu.Result.psm1`:** Canonical structured result model and JSON serializer (`New-WuuCommandResult`, `Get-WuuCommandCounts`, `Format-WuuResultJson`).
- **`src\Wuu.Reporting.psm1`:** Read-only deployment compliance reporting and export engine (`Get-WuuAuditHistory`, `Get-WuuDeploymentReport`, `Format-WuuReportTable`, `Export-WuuDeploymentReport`) with standalone fallback formatting for GUI sessions.
- **GUI Export (`ui\MainWindow.xaml` & `src\Wuu.Core.psm1`):** Added **File → Export Compliance Report...** (`ExportReportMenu`) to export deployment reports as CSV, JSON, or Markdown.
- **5 new headless test suites (30 → 35 total):** `Test-AuditTrail.ps1`, `Test-AuditConcurrency.ps1`, `Test-AuditAnchoring.ps1`, `Test-ResultModel.ps1`, and `Test-Reporting.ps1`.
