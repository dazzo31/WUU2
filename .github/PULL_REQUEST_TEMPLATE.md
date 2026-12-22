## Summary

<!-- Briefly describe what this PR changes and why. -->

## Related Issue

<!-- Fixes #123 -->

## Verification Checklist

- [ ] Targets Windows PowerShell 5.1 (no PS 7-only syntax; `.ps1`/`.psm1` saved as UTF-8 with BOM)
- [ ] `powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File Scripts\Validate-Release.ps1` passes
- [ ] `powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File Scripts\Invoke-TestSuites.ps1` passes
- [ ] No operator data (`ComputerList.config`, logs, `dist\*.zip`, or scratch scripts) included
- [ ] Documentation / `CHANGELOG.md` updated where applicable
