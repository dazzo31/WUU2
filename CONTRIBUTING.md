# Contributing to WUU2

Thank you for your interest in contributing to WUU2. Please follow these guidelines to keep the codebase reliable on Windows PowerShell 5.1.

## Development Requirements

- **Windows PowerShell 5.1** (primary target; do not introduce PowerShell 7-only syntax such as `??`, `&&`, or 3-argument `Join-Path`).
- **STA mode + Elevation** for launching the GUI:
  ```powershell
  powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\WUU.ps1
  ```
- **UTF-8 with BOM + CRLF** for all `.ps1`, `.psm1`, and `.psd1` files (enforced by `.editorconfig` and `.gitattributes`). PowerShell 5.1 misparses BOM-less UTF-8 files containing non-ASCII characters.

## Repository Layout

- `WUU.ps1` — thin entry point; keep application logic in `src\*.psm1`.
- `src\*.psm1` — PowerShell modules (`Wuu.Core`, `Wuu.State`, `Wuu.Configuration`, `Wuu.Gui`, `Wuu.Remote`, `Wuu.WindowsUpdate`, `Wuu.Workers`, etc.).
- `ui\*.xaml` — WPF layouts (`MainWindow.xaml`, `CredentialDialog.xaml`, `OUSelector.xaml`).
- `Scripts\` — runtime helper scripts (`Download-Patches.ps1`, `Install-Patches.ps1`, `Audit-WSUSUpdates.ps1`) and validation/test/packaging runners.
- `tests\Test-*.ps1` — headless regression tests (native PowerShell assertions, no Pester dependency).

## Before Opening a Pull Request

Run all local checks from the repository root:

```powershell
# 1. XAML load, control/event wiring, version constant, and hygiene check
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File Scripts\Validate-Release.ps1

# 2. Full headless regression test suite
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File Scripts\Invoke-TestSuites.ps1

# 3. Static analysis (if PSScriptAnalyzer is installed)
Invoke-ScriptAnalyzer -Path src -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

## Rules for Contributors

- **Never commit** `ComputerList.config`, `dist\*.zip`, `WUU_Debug_*.log`, `psexec.exe`, or personal/local scratch scripts (`Scripts\_*.ps1`).
- Keep UI updates off background threads: all WPF mutations must go through `$uiHash.<Control>.Dispatcher.Invoke(...)` or `src\Wuu.Gui.psm1`.
- Update `CHANGELOG.md` under `[Unreleased]` for user-visible changes.
- Write clear, concise commit messages with a subject line of 72 characters or fewer, separated from any body text by a blank line.

## Reporting Security Issues

Do **not** open a public issue for security vulnerabilities. See [SECURITY.md](SECURITY.md) for private reporting instructions.
