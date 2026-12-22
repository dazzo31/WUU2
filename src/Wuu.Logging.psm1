#Requires -Version 5.1
<#
.DESCRIPTION
Thread-safe debug logging and level wrappers.
#>

function Write-WuuLogEntry {
    <#
    .SYNOPSIS
    Fault-tolerant append of one log line. NEVER throws into the caller.
    .DESCRIPTION
    Debug logs written into OneDrive-synced folders hit "Stream was not
    readable" when the sync engine transiently locks/hydrates the file
    mid-write (PS 5.1 Add-Content opens with restrictive sharing). A logging
    failure must never kill a timer tick, a runspace creation, or a worker
    payload, so: take $LogLock, retry briefly, swallow the rest.
    Inline payload writes should delegate here instead of raw Add-Content.
    .NOTES
    Reads $global:LogPath / $global:LogLock (main session); callers inside
    isolated runspaces should pass -LogPath/-LogLock explicitly.
    #>
    param(
        [Parameter(Mandatory=$true)][string]$Message,
        [string]$LogPath = $global:LogPath,
        [object]$LogLock = $global:LogLock,
        [int]$MaxAttempts = 3
    )
    
    if (-not $LogPath) { return }
    if (-not $LogLock) { $LogLock = New-Object System.Object }

    $appender = Get-WuuWorkerLogAppender
    $null = & $appender -LogEntry $Message -Path $LogPath -Lock $LogLock -MaxAttempts $MaxAttempts
}

function Write-DebugLog {
    param(
        [string]$Message,
        [string]$Level = 'INFO',
        [string]$Computer = '',
        [switch]$ToConsole
    )
    
    # Skip logging if debug logging is disabled
    if (-not $global:EnableDebugLogging) {
        return
    }
    
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
    $logEntry = "[$timestamp] [$Level]$(if($Computer){" [$Computer]"}) $Message"
    
    # Fault-tolerant append (never throws - see Write-WuuLogEntry)
    Write-WuuLogEntry -Message $logEntry
    
    if ($ToConsole) {
        Write-Host $logEntry -ForegroundColor $(switch($Level){
            'ERROR' {'Red'}
            'WARN' {'Yellow'}
            'SUCCESS' {'Green'}
            'DEBUG' {'Cyan'}
            default {'White'}
        })
    }
}

function Write-InfoLog {
    param([string]$Message, [string]$Computer = '')
    Write-DebugLog $Message -Level 'INFO' -Computer $Computer
}

function Write-WarningLog {
    param([string]$Message, [string]$Computer = '')
    Write-DebugLog $Message -Level 'WARN' -Computer $Computer
}

function Write-ErrorLog {
    param([string]$Message, [string]$Computer = '')
    Write-DebugLog $Message -Level 'ERROR' -Computer $Computer
}

function Write-SuccessLog {
    param([string]$Message, [string]$Computer = '')
    Write-DebugLog $Message -Level 'SUCCESS' -Computer $Computer
}

function Get-WuuWorkerLogAppender {
    <#
    .SYNOPSIS
    Returns an unbound fault-tolerant log appender scriptblock for injection into worker runspaces.
    #>
    [CmdletBinding()]
    param()

    return [scriptblock]::Create({
        param([string]$LogEntry, [string]$Path = '', [object]$Lock = $null, [int]$MaxAttempts = 3)

        $effectivePath = if ($Path) { $Path } else { $LogPath }
        $effectiveLock = if ($Lock) { $Lock } else { $LogLock }
        if (-not $effectivePath) { return @{ Succeeded = $false; Attempts = 0 } }
        if (-not $effectiveLock) { $effectiveLock = New-Object System.Object }

        for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
            $lockTaken = $false
            try {
                [System.Threading.Monitor]::Enter($effectiveLock); $lockTaken = $true
                Add-Content -Path $effectivePath -Value $LogEntry -Force
                return @{ Succeeded = $true; Attempts = $attempt }
            } catch {
                if ($attempt -ge $MaxAttempts) { return @{ Succeeded = $false; Attempts = $attempt } }
                Start-Sleep -Milliseconds (100 * $attempt)
            } finally {
                if ($lockTaken) { [System.Threading.Monitor]::Exit($effectiveLock) }
            }
        }
        return @{ Succeeded = $false; Attempts = $MaxAttempts }
    }.ToString())
}

Export-ModuleMember -Function @('Write-WuuLogEntry', 'Get-WuuWorkerLogAppender', 'Write-DebugLog', 'Write-InfoLog', 'Write-WarningLog', 'Write-ErrorLog', 'Write-SuccessLog')

