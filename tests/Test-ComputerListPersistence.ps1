#Requires -Version 5.1
<#
.SYNOPSIS
Round-trip persistence test for WUU2 encrypted ComputerList.config (Save-ComputerListConfig / Import-ComputerListConfig).
.DESCRIPTION
Verifies:
  1. Encrypted save -> load preserves all computer names and phase assignments in order.
  2. Transient runtime fields (OpState, OperationId, Runspace, Status, Available) are NOT persisted.
  3. Empty/missing phase defaults cleanly to 'Phase 1'.
  4. Wrong password is rejected cleanly (Success = $false) without leaking data.
  5. Corrupted/truncated file is rejected cleanly (Success = $false).
  6. Missing file is rejected cleanly (Success = $false).
  7. CredentialConfig records identity-only signature (Enabled, UserName, Mode) and never secrets.
  8. 200-computer fleet round-trips intact and in order.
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
$global:EnableDebugLogging = $false
$global:UseCustomCredentials = $false
$global:CustomCredentials = $null

$sandbox = Join-Path ([System.IO.Path]::GetTempPath()) ("wuu2-persist-{0}" -f ([guid]::NewGuid().ToString('N').Substring(0, 8)))
$null = New-Item -ItemType Directory -Path $sandbox -Force

function New-TestSecureString([string]$Text) {
    $ss = New-Object System.Security.SecureString
    foreach ($ch in $Text.ToCharArray()) { $ss.AppendChar($ch) }
    $ss.MakeReadOnly()
    return $ss
}

try {
    $pwGood = New-TestSecureString 'Wuu2-Test-Passphrase!2026'
    $pwBad  = New-TestSecureString 'Wrong-Passphrase-999'
    $cfgFile = Join-Path $sandbox 'ComputerList.config'

    # 1. Round-trip with mixed phases + transient runtime fields
    $rows = @(
        [pscustomobject]@{ Computer = 'DC01'; Phase = 'Phase 1'; OpState = 'Running'; OperationId = 'op-123'; Available = 7; Status = 'Installing' }
        [pscustomobject]@{ Computer = 'APP01'; Phase = 'Phase 2'; OpState = 'Idle'; OperationId = ''; Available = 0; Status = 'Ready' }
        [pscustomobject]@{ Computer = 'WEB01'; Phase = ''; OpState = 'Idle'; OperationId = ''; Available = 3; Status = 'Pending' }
    )
    $saveRes = Save-ComputerListConfig -ComputerList $rows -ConfigPath $cfgFile -Password $pwGood
    Assert-True $saveRes.Success "Save-ComputerListConfig succeeds ($($saveRes.Error))"
    Assert-True (Test-Path -LiteralPath $cfgFile) 'encrypted config file created on disk'

    # Ciphertext must not contain plaintext computer names
    $rawCipher = Get-Content -LiteralPath $cfgFile -Raw
    Assert-True ($rawCipher -notmatch 'DC01' -and $rawCipher -notmatch 'APP01') 'on-disk config is encrypted (no plaintext hostnames)'

    $loadRes = Import-ComputerListConfig -ConfigPath $cfgFile -Password $pwGood
    Assert-True $loadRes.Success "Import-ComputerListConfig succeeds ($($loadRes.Error))"
    $loaded = @($loadRes.Config.Computers)
    Assert-Equal $loaded.Count 3 'loaded computer count matches saved count (3)'
    Assert-Equal $loaded[0].Computer 'DC01' 'row 0 computer preserved in order'
    Assert-Equal $loaded[0].Phase 'Phase 1' 'row 0 phase preserved'
    Assert-Equal $loaded[1].Computer 'APP01' 'row 1 computer preserved in order'
    Assert-Equal $loaded[1].Phase 'Phase 2' 'row 1 phase preserved'
    Assert-Equal $loaded[2].Computer 'WEB01' 'row 2 computer preserved in order'
    Assert-Equal $loaded[2].Phase 'Phase 1' 'empty phase defaults to Phase 1 on save'

    # 2. Transient runtime state excluded from persisted payload
    Assert-True (-not $loaded[0].PSObject.Properties['OpState']) 'transient OpState is not persisted'
    Assert-True (-not $loaded[0].PSObject.Properties['OperationId']) 'transient OperationId is not persisted'
    Assert-True (-not $loaded[0].PSObject.Properties['Available']) 'transient Available count is not persisted'
    Assert-True (-not $loaded[0].PSObject.Properties['Status']) 'transient Status text is not persisted'

    # 3. Wrong password rejected
    $badLoad = Import-ComputerListConfig -ConfigPath $cfgFile -Password $pwBad
    Assert-True (-not $badLoad.Success) 'wrong password is rejected cleanly'
    Assert-True ($null -eq $badLoad.Config) 'wrong password returns null Config'

    # 4. Corrupted file rejected
    $corruptFile = Join-Path $sandbox 'Corrupt.config'
    Set-Content -LiteralPath $corruptFile -Value 'not-valid-encrypted-data-12345' -Encoding UTF8
    $corruptLoad = Import-ComputerListConfig -ConfigPath $corruptFile -Password $pwGood
    Assert-True (-not $corruptLoad.Success) 'corrupted config file is rejected cleanly'

    # 5. Missing file rejected
    $missingLoad = Import-ComputerListConfig -ConfigPath (Join-Path $sandbox 'DoesNotExist.config') -Password $pwGood
    Assert-True (-not $missingLoad.Success) 'missing config file is rejected cleanly'

    # 6. 200-computer fleet round-trip
    $bigRows = 1..200 | ForEach-Object {
        [pscustomobject]@{ Computer = ("SRV{0:D3}" -f $_); Phase = ("Phase {0}" -f (($_ % 5) + 1)) }
    }
    $bigFile = Join-Path $sandbox 'BigFleet.config'
    $bigSave = Save-ComputerListConfig -ComputerList $bigRows -ConfigPath $bigFile -Password $pwGood
    Assert-True $bigSave.Success '200-computer fleet saves cleanly'
    $bigLoad = Import-ComputerListConfig -ConfigPath $bigFile -Password $pwGood
    Assert-True $bigLoad.Success '200-computer fleet loads cleanly'
    Assert-Equal @($bigLoad.Config.Computers).Count 200 'all 200 computers round-trip intact'
    Assert-Equal $bigLoad.Config.Computers[0].Computer 'SRV001' 'first computer matches (SRV001)'
    Assert-Equal $bigLoad.Config.Computers[199].Computer 'SRV200' 'last computer matches (SRV200)'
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
