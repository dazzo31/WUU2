# WUU2 v1.7.0 — Modern Slate Dark WPF Desktop GUI

**Minor release.** Introduces the modern, non-freezing Layered Slate Dark WPF desktop interface (`gui\MainWindow.xaml`, `Scripts\Start-WuuGui.ps1`, `Scripts\GuiBackend.ps1`, `Start-WuuGui.cmd`) alongside the classic `WUU.ps1` shell, backed by the full `src\*.psm1` engine and 37 headless test suites.

## Added

- **Modern Slate Dark WPF GUI (`gui\MainWindow.xaml`):**
  - Pure WPF XAML (no `x:Class`, no `x:Code`, pure 7-bit ASCII XML entities for zero PowerShell 5.1 mojibake).
  - Layered Slate Dark palette (`#0F172A` canvas, `#1E293B` cards, `#162033` panels/rail, `#0B1220` inputs, `#020617` `Consolas` log) with custom rounded `Button` (`PrimaryButton`, `SuccessButton`, `WarnButton`, `DangerButton`) and `TabItem` `ControlTemplate`s.
  - 4-row main Grid: Compact Header Card, 4 purpose-driven tabs (**Workflow** with `[DONE]`/`[NEXT]`/`[TODO]` step rail + Previous/Next footer, **Fleet** with toolbar + collapsed Troubleshooting & Process Recovery expander, **Compliance & Audit**, and **Diagnostics**), Compact Activity Bar with indeterminate ProgressBar & Cancel, and Collapsible Technical Log Drawer (`Height="0"`, `Visibility="Collapsed"` by default).
- **Pure Testable Backend (`Scripts\GuiBackend.ps1`):** Zero WPF references; exposes `Initialize-WuuGuiBackend`, `Get-WuuGuiHostSummary`, `ConvertFrom-WuuComputerInput`, `Invoke-WuuGuiFleetProbe`, `Invoke-WuuGuiRemotePatchAction` (audited remote `Download` / `Install` via `Invoke-WuuRemoteTask`), `Invoke-WuuGuiWsusAudit`, `Get-WuuGuiAdComputers`, `Get-WuuGuiAuditSummary`, `Export-WuuGuiComplianceReport`, and `Get-WuuGuiDiagnosticsReport`.
- **Thin STA Controller & Silent Launcher:** `Scripts\Start-WuuGui.ps1` (auto-STA relaunch, background `[RunspaceFactory]::CreateRunspace()` + `[PowerShell]::Create()` execution) and `Start-WuuGui.cmd`.
- **Headless Verification (`tests\Test-ModernGui.ps1`):** Verifies pure XAML loading, all 72 named control bindings, zero UTF-8 mojibake, initial collapsed/gated UX invariants, pure backend isolation, and DCOM/WMI localhost probing (37 headless suites total).

## Fixed

- Fixed empty-array parameter binding when calling `Get-WuuDeploymentReport` on fresh machines with no prior audit logs (`src\Wuu.Core.psm1` & `Scripts\GuiBackend.ps1`).
- Updated `Scripts\Package-WUU2.ps1` to ship `gui\` and `Start-WuuGui.cmd` in release zips.
