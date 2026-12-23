#Requires -Version 5.1
<#
.SYNOPSIS
Pure, testable PowerShell 5.1 backend for the modern WUU2 WPF GUI (no WPF references).
.DESCRIPTION
Wraps WUU2's src/*.psm1 engine modules so the WPF controller (scripts\Start-WuuGui.ps1)
stays thin and all business logic can be unit-tested headlessly.
#>

function Initialize-WuuGuiBackend {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$RepoRoot = (Split-Path $PSScriptRoot -Parent)
    )

    $corePath = Join-Path $RepoRoot 'src\Wuu.Core.psm1'
    if (-not (Test-Path -LiteralPath $corePath)) {
        throw "WUU2 engine not found at '$corePath'."
    }
    Import-Module $corePath -Global -DisableNameChecking -ErrorAction Stop
    Import-WuuModules -WuuRoot $RepoRoot
    Initialize-WuuConfiguration -WuuRoot $RepoRoot
    return [ordered]@{
        RepoRoot = $RepoRoot
        Version  = [string]$global:WuuVersion
        Loaded   = $true
    }
}

function Get-WuuGuiHostSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$RepoRoot = (Split-Path $PSScriptRoot -Parent)
    )

    $isAdmin = $false
    try {
        $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        $isAdmin = $false
    }

    $poolDiag = $null
    $poolCompat = $null
    if (Get-Command Get-WuuWorkerPoolDiagnostics -ErrorAction SilentlyContinue) {
        $poolDiag = Get-WuuWorkerPoolDiagnostics
    }
    if (Get-Command Test-PoolCompatibility -ErrorAction SilentlyContinue) {
        $cap = if ($global:MaxConcurrentJobs) { [int]$global:MaxConcurrentJobs } else { 10 }
        $poolCompat = Test-PoolCompatibility -MaxConcurrentJobs $cap
    }

    return [ordered]@{
        Version          = if ($global:WuuVersion) { [string]$global:WuuVersion } else { 'v1.6.0' }
        PowerShell       = $PSVersionTable.PSVersion.ToString()
        Elevated         = $isAdmin
        ApartmentState   = [string]$host.Runspace.ApartmentState
        PoolState        = if ($poolDiag) { [string]$poolDiag.State } else { 'Unavailable' }
        PoolCapacity     = if ($poolDiag) { [int]$poolDiag.Capacity } else { 0 }
        PoolCompatible   = if ($poolCompat) { [bool]$poolCompat.Compatible } else { $false }
        RepoRoot         = $RepoRoot
    }
}

function ConvertFrom-WuuComputerInput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][AllowEmptyString()][string]$InputText = '',
        [Parameter(Mandatory = $false)][string[]]$ExistingComputers = @()
    )

    $seen = @{}
    foreach ($existing in @($ExistingComputers)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$existing)) {
            $seen[([string]$existing).Trim().ToLowerInvariant()] = $true
        }
    }

    $added = New-Object System.Collections.Generic.List[string]
    $duplicates = 0
    if (-not [string]::IsNullOrWhiteSpace($InputText)) {
        foreach ($token in ($InputText -split '[\r\n\t,; ]+')) {
            $clean = $token.Trim()
            if (-not $clean) { continue }
            $key = $clean.ToLowerInvariant()
            if ($seen.ContainsKey($key)) {
                $duplicates++
            } else {
                $seen[$key] = $true
                $added.Add($clean)
            }
        }
    }

    return [ordered]@{
        Computers      = @($added.ToArray())
        DuplicateCount = $duplicates
    }
}

function Invoke-WuuGuiFleetProbe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Computers,
        [Parameter(Mandatory = $false)][AllowNull()][pscredential]$Credential = $null,
        [Parameter(Mandatory = $false)][int]$TimeoutSeconds = 10
    )

    $results = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($Computers)) {
        $name = if ($entry -is [string]) { $entry } else { [string]$entry.Computer }
        $phase = if ($entry -is [string] -or -not $entry.PSObject.Properties['Phase']) { 'Phase 1' } else { [string]$entry.Phase }
        if ([string]::IsNullOrWhiteSpace($name)) { continue }

        $isLocal = ($name -eq 'localhost' -or $name -eq $env:COMPUTERNAME)
        $effectiveCred = if ($isLocal) { $null } else { $Credential }

        $cimArgs = @{ ComputerName = $name; ClassName = 'Win32_ComputerSystem'; TimeoutSeconds = $TimeoutSeconds }
        if ($effectiveCred) { $cimArgs['Credential'] = $effectiveCred }
        $cim = Invoke-CimWithTimeout @cimArgs

        $svcStatus = 'Unknown'
        $state = 'Error'
        $reachable = 'No'
        $statusMsg = if ($cim.Error) { [string]$cim.Error } else { 'Host unreachable over DCOM/WMI' }

        if ($cim.Success) {
            $reachable = 'Yes'
            $svcArgs = @{ ComputerName = $name; ServiceName = 'wuauserv'; Action = 'Check'; TimeoutSeconds = $TimeoutSeconds }
            if ($effectiveCred) { $svcArgs['Credential'] = $effectiveCred }
            $svc = Invoke-ServiceWithTimeout @svcArgs
            if ($svc.Success) {
                $svcStatus = [string]$svc.Status
                $state = 'Ready'
                $statusMsg = "Reachable over DCOM/WMI (OS host: $($cim.Result.Name), wuauserv: $svcStatus)"
            } else {
                $state = 'Ready'
                $statusMsg = "Reachable over DCOM/WMI (wuauserv probe: $($svc.Error))"
            }
        }

        $results.Add([pscustomobject]@{
            Computer      = $name
            Phase         = $phase
            State         = $state
            Reachable     = $reachable
            ServiceStatus = $svcStatus
            Status        = $statusMsg
        })
    }

    return @($results.ToArray())
}

function Get-WuuGuiAuditSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$Period = 'all'
    )

    $hist = Get-WuuAuditHistory -Period $Period
    $records = if ($hist -and $hist.Records) { @($hist.Records) } else { @() }
    $report = if ($records.Count -eq 0) { Get-WuuDeploymentReport -Records @() } else { Get-WuuDeploymentReport -Records $records }
    $auditDir = Get-WuuAuditDirectory
    $latestLog = $null
    $chainVerdict = $null
    if ($auditDir -and (Test-Path -LiteralPath $auditDir)) {
        $latestFile = @(Get-ChildItem -LiteralPath $auditDir -Filter 'audit-*.jsonl' -File -Recurse -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1)
        if ($latestFile.Count -gt 0) {
            $latestLog = $latestFile[0].FullName
            $chainVerdict = Test-WuuAuditChain -LogPath $latestLog -Quiet
        }
    }

    return [ordered]@{
        Report       = $report
        Summary      = $report.Summary
        AuditDir     = $auditDir
        LatestLog    = $latestLog
        ChainChecked = if ($chainVerdict) { [int]$chainVerdict.Checked } else { 0 }
        ChainOk      = if ($chainVerdict) { [bool]$chainVerdict.Ok } else { $true }
        ChainProblem = if ($chainVerdict -and $chainVerdict.Problems -and $chainVerdict.Problems.Count -gt 0) { [string]$chainVerdict.Problems[0] } else { '' }
    }
}

function Export-WuuGuiComplianceReport {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory = $false)][ValidateSet('Csv', 'Json', 'Markdown')][string]$Format = 'Csv',
        [Parameter(Mandatory = $false)][string]$Period = 'all'
    )

    $hist = Get-WuuAuditHistory -Period $Period
    $records = if ($hist -and $hist.Records) { @($hist.Records) } else { @() }
    $report = if ($records.Count -eq 0) { Get-WuuDeploymentReport -Records @() } else { Get-WuuDeploymentReport -Records $records }
    return (Export-WuuDeploymentReport -Report $report -Path $Path -Format $Format)
}

function Get-WuuGuiDiagnosticsReport {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('Pool', 'ActiveDirectory', 'HostHealth')][string]$Kind,
        [Parameter(Mandatory = $false)][string]$RepoRoot = (Split-Path $PSScriptRoot -Parent)
    )

    $lines = New-Object System.Collections.Generic.List[string]
    switch ($Kind) {
        'Pool' {
            $diag = Get-WuuWorkerPoolDiagnostics
            $cap = if ($global:MaxConcurrentJobs) { [int]$global:MaxConcurrentJobs } else { 10 }
            $compat = Test-PoolCompatibility -MaxConcurrentJobs $cap
            $starved = Test-WuuWorkerPoolStarved
            $lines.Add('=== WORKER POOL DIAGNOSTICS ===')
            $lines.Add("State           : $($diag.State)")
            $lines.Add("Capacity        : $($diag.Min)..$($diag.Max) (MaxConcurrentJobs=$cap)")
            $lines.Add("Utilisation     : $($diag.Utilisation)")
            $lines.Add("Compatible      : $($compat.Compatible) - $($compat.Reason)")
            $lines.Add("Starved         : $($starved.Starved)")
            if ($diag.Note) { $lines.Add("Note            : $($diag.Note)") }
        }
        'ActiveDirectory' {
            $lines.Add('=== ACTIVE DIRECTORY CONNECTIVITY ===')
            foreach ($line in @(Test-WuuActiveDirectoryConnectivity -WuuRoot $RepoRoot)) {
                $lines.Add($line)
            }
        }
        'HostHealth' {
            $summary = Get-WuuGuiHostSummary -RepoRoot $RepoRoot
            $lines.Add('=== LOCAL HOST HEALTH ===')
            $lines.Add("WUU2 Version    : $($summary.Version)")
            $lines.Add("PowerShell      : $($summary.PowerShell)")
            $lines.Add("ApartmentState  : $($summary.ApartmentState)")
            $lines.Add("Elevated Admin  : $($summary.Elevated)")
            $lines.Add("Pool Capacity   : $($summary.PoolCapacity) (Compatible=$($summary.PoolCompatible))")
            $lines.Add("Repo Root       : $($summary.RepoRoot)")
        }
    }

    return ($lines.ToArray() -join [Environment]::NewLine)
}

function Invoke-WuuGuiRemotePatchAction {
    <#
    .SYNOPSIS Executes Download or Install on target computers via Invoke-WuuRemoteTask with audit trail recording.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Computers,
        [Parameter(Mandatory)][ValidateSet('Download', 'Install')][string]$Action,
        [Parameter(Mandatory = $false)][AllowNull()][pscredential]$Credential = $null,
        [Parameter(Mandatory = $false)][string]$RepoRoot = (Split-Path $PSScriptRoot -Parent),
        [Parameter(Mandatory = $false)][int]$TimeoutMinutes = 60
    )

    $scriptName = if ($Action -eq 'Download') { 'Download-Patches.ps1' } else { 'Install-Patches.ps1' }
    $scriptPath = Join-Path (Join-Path $RepoRoot 'Scripts') $scriptName
    if (-not (Test-Path -LiteralPath $scriptPath)) {
        throw "Remote patch script not found: $scriptPath"
    }

    $auditSession = $null
    try {
        if (Get-Command Start-WuuAuditSession -ErrorAction SilentlyContinue) {
            $auditSession = Start-WuuAuditSession -Action $Action.ToLowerInvariant()
        }
    } catch {
        $auditSession = $null
    }

    $results = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($Computers)) {
        $name = if ($entry -is [string]) { $entry } else { [string]$entry.Computer }
        $phase = if ($entry -is [string] -or -not $entry.PSObject.Properties['Phase']) { 'Phase 1' } else { [string]$entry.Phase }
        if ([string]::IsNullOrWhiteSpace($name)) { continue }

        $isLocal = ($name -eq 'localhost' -or $name -eq $env:COMPUTERNAME)
        $effectiveCred = if ($isLocal) { $null } else { $Credential }

        $taskResult = $null
        try {
            $execBlock = {
                Invoke-WuuRemoteTask -ComputerName $name -ScriptPath $scriptPath -Operation $Action `
                    -Credential $effectiveCred -TimeoutMinutes $TimeoutMinutes
            }
            if ($auditSession -and (Get-Command Invoke-WuuAuditedAction -ErrorAction SilentlyContinue)) {
                $audited = Invoke-WuuAuditedAction -Session $auditSession -Action $Action.ToLowerInvariant() `
                    -Targets @($name) -Reason "Modern GUI $Action" -Body $execBlock
                $taskResult = if ($audited -and $audited.PSObject.Properties['Result']) { $audited.Result } else { $audited }
            } else {
                $taskResult = & $execBlock
            }

            $ok = [bool]($taskResult -and $taskResult.Success)
            $msg = if ($ok) {
                "$Action completed successfully."
            } elseif ($taskResult -and $taskResult.Error) {
                "$Action failed: $($taskResult.Error)"
            } else {
                "$Action did not complete."
            }
            $results.Add([pscustomobject]@{
                Computer      = $name
                Phase         = $phase
                State         = if ($ok) { 'Complete' } else { 'Error' }
                Reachable     = if ($ok) { 'Yes' } else { 'Unknown' }
                ServiceStatus = 'Active'
                Status        = $msg
            })
        } catch {
            $results.Add([pscustomobject]@{
                Computer      = $name
                Phase         = $phase
                State         = 'Error'
                Reachable     = 'Unknown'
                ServiceStatus = 'Unknown'
                Status        = "$Action error: $($_.Exception.Message)"
            })
        }
    }

    return @($results.ToArray())
}

function Invoke-WuuGuiWsusAudit {
    <#
    .SYNOPSIS Runs Scripts\Audit-WSUSUpdates.ps1 in a bounded child process and returns the report text.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$ComputerName = $env:COMPUTERNAME,
        [Parameter(Mandatory = $false)][string]$RepoRoot = (Split-Path $PSScriptRoot -Parent),
        [Parameter(Mandatory = $false)][int]$TimeoutSeconds = 60
    )

    $auditScript = Join-Path (Join-Path $RepoRoot 'Scripts') 'Audit-WSUSUpdates.ps1'
    if (-not (Test-Path -LiteralPath $auditScript)) {
        return "ERROR: WSUS audit script not found at '$auditScript'."
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$auditScript`" -ComputerName `"$ComputerName`""
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $proc = [System.Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
        try { $proc.Kill() } catch { <# Best-effort timeout kill #> }
        return "WSUS audit timed out after ${TimeoutSeconds}s for '$ComputerName'."
    }
    $text = $outTask.Result
    $errText = $errTask.Result
    if ($errText) { $text += [Environment]::NewLine + '--- STDERR ---' + [Environment]::NewLine + $errText }
    return $text
}

function Get-WuuGuiAdComputers {
    <#
    .SYNOPSIS Queries enabled Active Directory computer accounts cleanly (never throws on workgroup hosts).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$LdapPath = '',
        [Parameter(Mandatory = $false)][int]$MaxResults = 500
    )

    try {
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        if (-not [string]::IsNullOrWhiteSpace($LdapPath)) {
            $searcher.SearchRoot = New-Object System.DirectoryServices.DirectoryEntry($LdapPath)
        } else {
            $null = [System.DirectoryServices.ActiveDirectory.Domain]::GetCurrentDomain()
        }
        $searcher.Filter = '(&(objectCategory=computer)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
        $searcher.PropertiesToLoad.Add('name') | Out-Null
        $searcher.SizeLimit = $MaxResults
        $found = $searcher.FindAll()
        $names = New-Object System.Collections.Generic.List[string]
        foreach ($item in $found) {
            if ($item.Properties['name'] -and $item.Properties['name'].Count -gt 0) {
                $n = [string]$item.Properties['name'][0]
                if (-not [string]::IsNullOrWhiteSpace($n)) { $names.Add($n.Trim()) }
            }
        }
        return [ordered]@{ Success = $true; Computers = @($names.ToArray() | Sort-Object -Unique); Error = $null }
    } catch {
        return [ordered]@{ Success = $false; Computers = @(); Error = $_.Exception.Message }
    }
}
