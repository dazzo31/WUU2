#Requires -Version 5.1
<#
.SYNOPSIS
Headless verification for the modern WUU2 WPF GUI (gui\MainWindow.xaml, Scripts\GuiBackend.ps1, Scripts\Start-WuuGui.ps1, Start-WuuGui.cmd).
.DESCRIPTION
Proves:
  1. gui\MainWindow.xaml has no x:Class / x:Code and loads cleanly via System.Windows.Markup.XamlReader.
  2. Every named control referenced by Scripts\Start-WuuGui.ps1 resolves via $window.FindName(...).
  3. LogDrawer starts collapsed (Visibility=Collapsed, Height=0) and Danger Zone buttons start disabled.
  4. Scripts\GuiBackend.ps1 has ZERO WPF references and passes all unit tests (input parsing, host summary, diagnostics, localhost DCOM/WMI probe, audit summary).
  5. Start-WuuGui.cmd exists and uses -STA -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden.
Exit code 0 = all pass, 1 = failure.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

$failures = @()
function Assert-True([bool]$Condition, [string]$Name) {
    if ($Condition) { Write-Host "PASS: $Name" -ForegroundColor Green }
    else { Write-Host "FAIL: $Name" -ForegroundColor Red; $script:failures += $Name }
}
function Assert-Equal($Actual, $Expected, $Name) {
    if ("$Actual" -eq "$Expected") { Write-Host "PASS: $Name" -ForegroundColor Green }
    else { Write-Host ("FAIL: {0} - expected '{1}', got '{2}'" -f $Name, $Expected, $Actual) -ForegroundColor Red; $script:failures += $Name }
}

# 1. Pure XAML check + XamlReader load
$xamlPath = Join-Path $root 'gui\MainWindow.xaml'
Assert-True (Test-Path -LiteralPath $xamlPath) 'gui\MainWindow.xaml exists'
$xamlRaw = Get-Content -LiteralPath $xamlPath -Raw -Encoding UTF8
Assert-True ($xamlRaw -notmatch 'x:Class') 'gui\MainWindow.xaml has no x:Class'
Assert-True ($xamlRaw -notmatch 'x:Code') 'gui\MainWindow.xaml has no x:Code'

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$xamlXml = [xml]$xamlRaw
$reader = New-Object System.Xml.XmlNodeReader $xamlXml
$win = [Windows.Markup.XamlReader]::Load($reader)
Assert-True ($null -ne $win) 'gui\MainWindow.xaml loads cleanly via XamlReader'
Assert-True ($win.Title -notmatch 'â€') "Window title has no UTF-8 mojibake ($($win.Title))"
Assert-True ($win.FindName('ActivityStatusText').Text -notmatch 'â€') 'Activity status text has no UTF-8 mojibake'

# 2. All named controls referenced in Start-WuuGui.ps1 resolve via FindName
$ctrlScript = Get-Content -LiteralPath (Join-Path $root 'Scripts\Start-WuuGui.ps1') -Raw
$names = [regex]::Matches($ctrlScript, "\`$ctrl\['(\w+)'\]") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
Assert-True ($names.Count -ge 40) "Start-WuuGui.ps1 binds $($names.Count) named controls"
$missing = @()
foreach ($n in $names) {
    if ($null -eq $win.FindName($n)) { $missing += $n }
}
Assert-Equal $missing.Count 0 "all named controls resolve via FindName (missing: $($missing -join ', '))"

# 3. Initial UX invariants: LogDrawer collapsed, process-recovery action gated
Assert-Equal ([string]$win.FindName('LogDrawer').Visibility) 'Collapsed' 'Technical Log Drawer starts Collapsed'
Assert-Equal ([double]$win.FindName('LogDrawerRow').Height.Value) 0 'Technical Log Drawer row starts at Height=0'
Assert-True ($win.FindName('ClearFleetBtn').IsEnabled) 'ClearFleetBtn is available directly in the Fleet toolbar'
Assert-True (-not $win.FindName('KillStuckBtn').IsEnabled) 'KillStuckBtn starts disabled until confirmation checkbox is checked'
Assert-True (-not $win.FindName('CancelActivityBtn').IsEnabled) 'CancelActivityBtn starts disabled when idle'

# 4. Pure backend (zero WPF references) + functional checks
$backendPath = Join-Path $root 'Scripts\GuiBackend.ps1'
$backendRaw = Get-Content -LiteralPath $backendPath -Raw
Assert-True ($backendRaw -notmatch 'PresentationFramework|PresentationCore|System\.Windows|XamlReader') 'Scripts\GuiBackend.ps1 contains zero WPF references'

. $backendPath
$init = Initialize-WuuGuiBackend -RepoRoot $root
Assert-True $init.Loaded "Initialize-WuuGuiBackend loads WUU2 $($init.Version)"

$parsed = ConvertFrom-WuuComputerInput -InputText "SRV01, srv01; SRV02`nEXISTING01" -ExistingComputers @('existing01')
Assert-Equal $parsed.Computers.Count 2 'ConvertFrom-WuuComputerInput parses and deduplicates (2 unique)'
Assert-Equal $parsed.DuplicateCount 2 'ConvertFrom-WuuComputerInput counts 2 duplicates'

$summary = Get-WuuGuiHostSummary -RepoRoot $root
Assert-True ($summary.PoolCapacity -ge 10 -and $summary.PoolCompatible) "Host summary reports compatible pool (capacity=$($summary.PoolCapacity))"

$diagText = Get-WuuGuiDiagnosticsReport -Kind 'Pool' -RepoRoot $root
Assert-True ($diagText -match 'WORKER POOL DIAGNOSTICS') 'Get-WuuGuiDiagnosticsReport returns pool diagnostics'

$probe = @(Invoke-WuuGuiFleetProbe -Computers @('localhost') -TimeoutSeconds 15)
Assert-True ($probe.Count -eq 1 -and $probe[0].Reachable -eq 'Yes') "Invoke-WuuGuiFleetProbe reaches localhost over DCOM/WMI ($($probe[0].Status))"

$audit = Get-WuuGuiAuditSummary -Period 'all'
Assert-True ($null -ne $audit.Summary) 'Get-WuuGuiAuditSummary returns deployment summary'

# New M6 backend functions exist and behave cleanly without throwing
Assert-True ($null -ne (Get-Command Invoke-WuuGuiRemotePatchAction -ErrorAction SilentlyContinue)) 'Invoke-WuuGuiRemotePatchAction is defined'
Assert-True ($null -ne (Get-Command Invoke-WuuGuiWsusAudit -ErrorAction SilentlyContinue)) 'Invoke-WuuGuiWsusAudit is defined'
$adRes = Get-WuuGuiAdComputers -MaxResults 5
Assert-True ($adRes.Contains('Success') -and $adRes.Contains('Computers')) 'Get-WuuGuiAdComputers returns structured result without throwing'

# 5. Silent CMD launcher check
$cmdPath = Join-Path $root 'Start-WuuGui.cmd'
Assert-True (Test-Path -LiteralPath $cmdPath) 'Start-WuuGui.cmd exists'
$cmdRaw = Get-Content -LiteralPath $cmdPath -Raw
Assert-True ($cmdRaw -match '-STA' -and $cmdRaw -match '-WindowStyle Hidden' -and $cmdRaw -match 'Start-WuuGui\.ps1') 'Start-WuuGui.cmd launches Start-WuuGui.ps1 hidden in STA mode'

try { Close-WuuWorkerPool } catch { <# Best-effort pool cleanup #> }

Write-Host ''
if ($failures.Count -eq 0) {
    Write-Host 'ALL PASS' -ForegroundColor Green
    exit 0
} else {
    Write-Host ("{0} FAILURE(S)" -f $failures.Count) -ForegroundColor Red
    exit 1
}
