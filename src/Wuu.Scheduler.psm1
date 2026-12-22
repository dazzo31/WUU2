#Requires -Version 5.1
<#
.DESCRIPTION
Wuu.Scheduler - dedicated scheduling, admission queueing, retry promotion, and worker helper surface.
Extracted from Wuu.WindowsUpdate / Wuu.Core to mirror WUU2-CLI's layered architecture.
#>

$script:WuuSchedulerCtx = $null

function Initialize-WuuSchedulerContext {
    param([Parameter(Mandatory)][hashtable]$Context)
    $script:WuuSchedulerCtx = $Context
}

function Add-WuuWorkerHelper {
    <#
    .SYNOPSIS Wires the standard helper set into a worker runspace's session state.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$SessionState,
        [Parameter(Mandatory = $false)][AllowNull()]$StateStore = $null,
        [Parameter(Mandatory = $false)][AllowNull()]$LogPath = $null,
        [Parameter(Mandatory = $false)][AllowNull()]$LogLock = $null,
        [Parameter(Mandatory = $false)][AllowNull()]$BackgroundProcessing = $null,
        [Parameter(Mandatory = $false)][AllowNull()][hashtable]$Extra = $null
    )

    $wired = 0
    $SessionState.SetVariable('stateStore', $StateStore); $wired++
    $SessionState.SetVariable('LogPath', $LogPath); $wired++
    $SessionState.SetVariable('LogLock', $LogLock); $wired++
    $SessionState.SetVariable('WriteLogFileScript', (Get-WuuWorkerLogAppender)); $wired++

    if ($null -ne $BackgroundProcessing) {
        $SessionState.SetVariable('backgroundProcessing', $BackgroundProcessing); $wired++
    }

    if ($Extra) {
        foreach ($k in $Extra.Keys) {
            $SessionState.SetVariable([string]$k, $Extra[$k]); $wired++
        }
    }

    return $wired
}

function Test-WuuWorkerVariableState {
    <#
    .SYNOPSIS Returns 'DEFINED', 'ABSENT', or 'BUSY' for a variable in a worker runspace.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowNull()]$Runspace,
        [Parameter(Mandatory)][string]$Name
    )

    if ($null -eq $Runspace) { return 'ABSENT' }

    try {
        $state = $Runspace.RunspaceStateInfo.State
        if ($state -ne 'Opened') { return 'BUSY' }
    } catch {
        return 'ABSENT'
    }

    $probe = [powershell]::Create()
    try {
        $probe.Runspace = $Runspace
        $null = $probe.AddScript('param($n) if (Get-Variable -Name $n -ErrorAction SilentlyContinue) { "DEFINED" } else { "ABSENT" }').AddArgument($Name)
        $res = @($probe.Invoke())
        $text = ($res -join '').Trim()
        if ($text -eq 'DEFINED' -or $text -eq 'ABSENT') { return $text }
        return 'ABSENT'
    } catch {
        return 'BUSY'
    } finally {
        try { $probe.Dispose() } catch { }
    }
}

function Test-WuuWorkerVariableDefined {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowNull()]$Runspace,
        [Parameter(Mandatory)][string]$Name
    )
    return ((Test-WuuWorkerVariableState -Runspace $Runspace -Name $Name) -eq 'DEFINED')
}

function Test-WuuWorkerHelperSurface {
    <#
    .SYNOPSIS Reports which standard worker helpers a runspace exposes. Never throws.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][AllowNull()]$Runspace = $null
    )

    $required = @('stateStore', 'LogPath', 'LogLock', 'WriteLogFileScript')
    if ($null -eq $Runspace) {
        return @{ Busy = $false; Present = @(); Missing = $required; Note = 'no runspace supplied' }
    }

    $present = @()
    $missing = @()
    foreach ($name in $required) {
        try {
            $v = $Runspace.SessionStateProxy.GetVariable($name)
        } catch {
            return @{ Busy = $true; Present = $present; Missing = $missing; Note = $_.Exception.Message }
        }

        if ($null -ne $v) {
            $present += $name
        } else {
            $state = Test-WuuWorkerVariableState -Runspace $Runspace -Name $name
            if ($state -eq 'DEFINED') { $present += $name } else { $missing += $name }
        }
    }

    return @{ Busy = $false; Present = $present; Missing = $missing; Note = '' }
}

function Start-PendingUpdateCheck {
    <#
    .SYNOPSIS Scheduler tick: promotes due timeout retries and submits queued operations under the concurrency cap.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][hashtable]$Context = $null
    )
    $ctx = if ($Context) { $Context } elseif ($script:WuuSchedulerCtx) { $script:WuuSchedulerCtx } else { $global:WuuCtx }
    if (-not $ctx) { return }

    $backgroundProcessing = $ctx.BackgroundProcessing
    $jobs = $ctx.Jobs
    $stateStore = $ctx.StateStore
    if (-not $stateStore) { try { $stateStore = $global:stateStore } catch { $stateStore = $null } }
    $MaxConcurrentJobs = $ctx.MaxConcurrentJobs
    if ($null -eq $MaxConcurrentJobs) { $MaxConcurrentJobs = $global:MaxConcurrentJobs }

    if ($backgroundProcessing -and $backgroundProcessing.Suspended) { return }
    if (-not $stateStore) { return }

    # Promote due Phase-E timeout retries under the shared state gate
    $retryGateHeld = Enter-WuuStateLock -Store $stateStore
    if ($retryGateHeld) {
        try {
            $now = [DateTime]::Now
            foreach ($item in @($stateStore.Rows)) {
                if ($item.PSObject.Properties['RetryAt'] -and $item.RetryAt -and $item.RetryAt -le $now) {
                    $item.RetryAt = $null
                    $item.Pending = $true
                }
            }
        } finally { Exit-WuuStateLock -Store $stateStore }
    }

    $pendingItems = @($stateStore.Rows | Where-Object { $_.Pending })
    foreach ($item in $pendingItems) {
        if ($jobs.Count -ge $MaxConcurrentJobs) { break }
        if (Test-WuuComputerBusy -Row $item -IgnorePending) { continue }
        if (-not (Test-PhaseReady -Phase $item.Phase)) {
            if ($item.Status -notlike 'Waiting for previous phase*') {
                $waitGateHeld = Enter-WuuStateLock -Store $stateStore
                if ($waitGateHeld) {
                    try {
                        $item.Status = "Waiting for previous phase to complete. Current phase: $($item.Phase)"
                        if ($item.PSObject.Properties['State']) { $item.State = 'Queued' }
                    } finally { Exit-WuuStateLock -Store $stateStore }
                }
                $stateStore.Touch()
            }
            continue
        }

        # Resolve op without clearing Pending/PendingOp until Start-UpdateCheckJob accepts submission
        $op = 'Check'
        $hasPendingOp = $false
        $peekGateHeld = Enter-WuuStateLock -Store $stateStore
        if ($peekGateHeld) {
            try {
                if ($item.PSObject.Properties['PendingOp'] -and $item.PendingOp) {
                    $op = $item.PendingOp
                    $hasPendingOp = $true
                }
            } finally { Exit-WuuStateLock -Store $stateStore }
        }

        $admitted = Start-UpdateCheckJob -ComputerItem $item -Op $op -IgnorePending
        if ($admitted) {
            $clearGateHeld = Enter-WuuStateLock -Store $stateStore
            if ($clearGateHeld) {
                try {
                    $item.Pending = $false
                    if ($hasPendingOp -and $item.PSObject.Properties['PendingOp'] -and $item.PendingOp -eq $op) {
                        $item.PendingOp = $null
                    }
                } finally { Exit-WuuStateLock -Store $stateStore }
            }
            $stateStore.Touch()
        }
    }
}

Export-ModuleMember -Function @(
    'Initialize-WuuSchedulerContext',
    'Add-WuuWorkerHelper',
    'Test-WuuWorkerHelperSurface',
    'Test-WuuWorkerVariableDefined',
    'Test-WuuWorkerVariableState',
    'Start-PendingUpdateCheck'
)
