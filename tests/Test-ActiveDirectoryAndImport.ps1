#Requires -Version 5.1
<#
.SYNOPSIS
Unit tests for Wuu.ActiveDirectory.psm1 and Wuu.FileImport.psm1 (Milestone 5 extraction).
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

Import-Module (Join-Path $root 'src\Wuu.Core.psm1') -Force -DisableNameChecking
Import-WuuModules -WuuRoot $root

# 1. Wuu.ActiveDirectory diagnostics never throw (even on non-domain machines)
$adCmd = Get-Command Test-WuuActiveDirectoryConnectivity -ErrorAction SilentlyContinue
Assert-True ($null -ne $adCmd) 'Test-WuuActiveDirectoryConnectivity is exported'
$adLines = @(Test-WuuActiveDirectoryConnectivity -WuuRoot $root)
Assert-True ($adLines.Count -ge 4) "AD connectivity check returns structured diagnostic lines ($($adLines.Count))"
Assert-True (($adLines -join "`n") -match 'OUSelector\.xaml found') 'AD check verifies ui\OUSelector.xaml presence'

# 2. Wuu.FileImport CSV & TXT parsing + deduplication
$sandbox = Join-Path ([System.IO.Path]::GetTempPath()) ("wuu2-import-{0}" -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
$null = New-Item -ItemType Directory -Path $sandbox -Force

try {
    # CSV auto-detection + dedup against existing fleet
    $csvPath = Join-Path $sandbox 'fleet.csv'
    @(
        'Hostname,Owner'
        'SRV01,Ops'
        'srv01,Ops'
        'SRV02,Ops'
        'EXISTING01,Ops'
    ) | Set-Content -LiteralPath $csvPath -Encoding UTF8

    $csvRes = Import-WuuComputerListFile -Path $csvPath -ExistingComputers @('existing01')
    Assert-True $csvRes.Success 'CSV import succeeds with auto-detected Hostname column'
    Assert-Equal $csvRes.Computers.Count 2 'CSV deduplicates within file and against existing fleet (2 unique)'
    Assert-Equal $csvRes.DuplicateCount 2 'CSV reports 2 duplicates skipped'
    Assert-Equal $csvRes.Computers[0] 'SRV01' 'first CSV computer preserved (SRV01)'
    Assert-Equal $csvRes.Computers[1] 'SRV02' 'second CSV computer preserved (SRV02)'

    # CSV with unknown column triggers NeedsColumnSelection
    $unkCsv = Join-Path $sandbox 'unknown.csv'
    @('ColA,ColB', 'val1,val2') | Set-Content -LiteralPath $unkCsv -Encoding UTF8
    $unkRes = Import-WuuComputerListFile -Path $unkCsv
    Assert-True (-not $unkRes.Success -and $unkRes.NeedsColumnSelection) 'unrecognized CSV columns request explicit selection'

    # Explicit ColumnName override works
    $ovRes = Import-WuuComputerListFile -Path $unkCsv -ColumnName 'ColA'
    Assert-True ($ovRes.Success -and $ovRes.Computers.Count -eq 1 -and $ovRes.Computers[0] -eq 'val1') 'explicit -ColumnName imports successfully'

    # TXT with comments, blank lines, and multi-token lines
    $txtPath = Join-Path $sandbox 'fleet.txt'
    @(
        '# comment line'
        ''
        'APP01, APP02; APP03'
        '  APP02  '
    ) | Set-Content -LiteralPath $txtPath -Encoding UTF8
    $txtRes = Import-WuuComputerListFile -Path $txtPath
    Assert-True $txtRes.Success 'TXT import succeeds'
    Assert-Equal $txtRes.Computers.Count 3 'TXT parses delimited tokens, skips comments/blanks, deduplicates (3)'
    Assert-Equal $txtRes.DuplicateCount 1 'TXT reports 1 duplicate'

    # Missing file fails cleanly
    $missRes = Import-WuuComputerListFile -Path (Join-Path $sandbox 'nope.txt')
    Assert-True (-not $missRes.Success) 'missing file returns Success=$false cleanly'
} finally {
    Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
if ($failures.Count -eq 0) {
    Write-Host 'ALL PASS' -ForegroundColor Green
    exit 0
} else {
    Write-Host ("{0} FAILURE(S)" -f $failures.Count) -ForegroundColor Red
    exit 1
}
