#Requires -Version 5.1
<#
.SYNOPSIS
Thin WPF UI controller for the modern WUU2 desktop GUI.
.DESCRIPTION
Ensures an STA thread (relaunching with -STA if needed), loads gui\MainWindow.xaml via
System.Windows.Markup.XamlReader, binds named controls via $window.FindName(...), and runs
all slow/external operations in background [RunspaceFactory]::CreateRunspace() +
[PowerShell]::Create() jobs so the UI thread never freezes.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

# Ensure STA apartment state for WPF
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
    Start-Process -FilePath 'powershell.exe' -ArgumentList @(
        '-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
        '-File', "`"$PSCommandPath`""
    )
    exit 0
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$repoRoot = Split-Path $PSScriptRoot -Parent
$xamlPath = Join-Path $repoRoot 'gui\MainWindow.xaml'
$backendPath = Join-Path $PSScriptRoot 'GuiBackend.ps1'

if (-not (Test-Path -LiteralPath $xamlPath)) { throw "XAML layout not found: $xamlPath" }
if (-not (Test-Path -LiteralPath $backendPath)) { throw "GUI backend not found: $backendPath" }

. $backendPath
$backendInfo = Initialize-WuuGuiBackend -RepoRoot $repoRoot

# Load pure XAML via XamlReader (explicit -Encoding UTF8 prevents PS 5.1 ANSI mojibake)
$xamlXml = [xml](Get-Content -LiteralPath $xamlPath -Raw -Encoding UTF8)
$xmlReader = New-Object System.Xml.XmlNodeReader $xamlXml
$window = [Windows.Markup.XamlReader]::Load($xmlReader)

# Bind named controls
$ctrl = @{}
foreach ($name in @(
    'LogDrawerRow', 'HeaderSubtitleText', 'HeaderStatusPill', 'HeaderStatusText',
    'RefreshHeaderBtn', 'QuickCheckBtn', 'MainTabs',
    'RailStep1Btn', 'RailStep2Btn', 'RailStep3Btn', 'RailStep4Btn',
    'Step1Badge', 'Step2Badge', 'Step3Badge', 'Step4Badge',
    'RailFleetSummaryText', 'RailCredSummaryText',
    'Step1Panel', 'Step2Panel', 'Step3Panel', 'Step4Panel',
    'ManualComputersInput', 'ManualPhaseCombo', 'AddManualComputersBtn',
    'ImportFileBtn', 'ImportAdBtn', 'LoadEncryptedBtn', 'SaveEncryptedBtn',
    'UseCustomCredCheck', 'CredUsernameBox', 'CredPasswordBox', 'ApplyCredBtn', 'ClearCredBtn',
    'StepCheckUpdatesBtn', 'StepDownloadUpdatesBtn', 'StepInstallUpdatesBtn', 'StepAuditWsusBtn', 'MaxJobsBox', 'DebugLoggingCheck',
    'StepVerifyAuditBtn', 'StepExportCsvBtn', 'StepExportJsonBtn', 'StepExportMdBtn',
    'PrevStepBtn', 'NextStepBtn',
    'FleetCheckBtn', 'FleetDownloadBtn', 'FleetInstallBtn', 'FleetImportBtn', 'FleetImportAdBtn', 'FleetRemoveSelectedBtn', 'FleetCountText', 'FleetGrid',
    'DangerConfirmCheck', 'ClearFleetBtn', 'KillStuckBtn',
    'StatTotalRuns', 'StatSucceededRuns', 'StatFailedRuns', 'StatRefusedRuns',
    'AuditRefreshBtn', 'AuditVerifyChainBtn', 'AuditExportReportBtn', 'AuditSummaryDetailText',
    'DiagRunPoolBtn', 'DiagRunAdBtn', 'DiagRunHealthBtn', 'DiagOutputBox',
    'ActivityProgress', 'ActivityStatusText', 'CancelActivityBtn', 'ToggleLogBtn',
    'LogDrawer', 'ClearLogBtn', 'TechnicalLogBox'
)) {
    $ctrl[$name] = $window.FindName($name)
}

# UI State
$script:currentStep = 1
$script:stepDone = @{ 1 = $false; 2 = $true; 3 = $false; 4 = $false }
$script:logExpanded = $false
$script:activeJob = $null
$script:fleetRows = New-Object System.Collections.ObjectModel.ObservableCollection[object]
$ctrl['FleetGrid'].ItemsSource = $script:fleetRows

function Write-TechnicalLog {
    param([string]$Message, [string]$Level = 'INFO')
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format 'HH:mm:ss'), $Level, $Message
    $ctrl['TechnicalLogBox'].AppendText($line + [Environment]::NewLine)
    $ctrl['TechnicalLogBox'].ScrollToEnd()
}

function Set-LogDrawerVisible {
    param([bool]$Show)
    $script:logExpanded = $Show
    if ($Show) {
        $ctrl['LogDrawer'].Visibility = 'Visible'
        $ctrl['LogDrawerRow'].Height = New-Object System.Windows.GridLength(170)
        $ctrl['ToggleLogBtn'].Content = 'Hide Technical Log'
    } else {
        $ctrl['LogDrawer'].Visibility = 'Collapsed'
        $ctrl['LogDrawerRow'].Height = New-Object System.Windows.GridLength(0)
        $ctrl['ToggleLogBtn'].Content = 'Show Technical Log'
    }
}

function Set-HeaderStatus {
    param([string]$Text, [string]$AccentHex = '#38BDF8')
    $brush = (New-Object System.Windows.Media.BrushConverter).ConvertFromString($AccentHex)
    $ctrl['HeaderStatusText'].Text = $Text
    $ctrl['HeaderStatusText'].Foreground = $brush
    $ctrl['HeaderStatusPill'].BorderBrush = $brush
}

function Update-FleetCounters {
    $count = $script:fleetRows.Count
    $ctrl['FleetCountText'].Text = "$count host$(if ($count -ne 1) { 's' })"
    $ctrl['RailFleetSummaryText'].Text = "$count computer$(if ($count -ne 1) { 's' }) loaded"
    $script:stepDone[1] = ($count -gt 0)
    Update-WorkflowView
}

function Update-WorkflowView {
    $panels = @{ 1 = $ctrl['Step1Panel']; 2 = $ctrl['Step2Panel']; 3 = $ctrl['Step3Panel']; 4 = $ctrl['Step4Panel'] }
    $badges = @{ 1 = $ctrl['Step1Badge']; 2 = $ctrl['Step2Badge']; 3 = $ctrl['Step3Badge']; 4 = $ctrl['Step4Badge'] }
    $rails  = @{ 1 = $ctrl['RailStep1Btn']; 2 = $ctrl['RailStep2Btn']; 3 = $ctrl['RailStep3Btn']; 4 = $ctrl['RailStep4Btn'] }
    $conv = New-Object System.Windows.Media.BrushConverter

    foreach ($i in 1..4) {
        $panels[$i].Visibility = if ($i -eq $script:currentStep) { 'Visible' } else { 'Collapsed' }
        $rails[$i].Background = $conv.ConvertFromString($(if ($i -eq $script:currentStep) { '#1E293B' } else { '#162033' }))
        if ($script:stepDone[$i]) {
            $badges[$i].Text = '[DONE]'
            $badges[$i].Foreground = $conv.ConvertFromString('#22C55E')
        } elseif ($i -eq $script:currentStep) {
            $badges[$i].Text = '[NEXT]'
            $badges[$i].Foreground = $conv.ConvertFromString('#38BDF8')
        } else {
            $badges[$i].Text = '[TODO]'
            $badges[$i].Foreground = $conv.ConvertFromString('#94A3B8')
        }
    }

    $ctrl['PrevStepBtn'].IsEnabled = ($script:currentStep -gt 1)
    $ctrl['NextStepBtn'].IsEnabled = ($script:currentStep -lt 4)
}

# Background job runner using RunspaceFactory + PowerShell.Create + DispatcherTimer
$script:pollTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:pollTimer.Interval = [TimeSpan]::FromMilliseconds(150)
$script:pollTimer.Add_Tick({
    if (-not $script:activeJob) { $script:pollTimer.Stop(); return }
    if (-not $script:activeJob.Handle.IsCompleted) { return }

    $job = $script:activeJob
    $script:activeJob = $null
    $script:pollTimer.Stop()

    $ctrl['ActivityProgress'].Visibility = 'Collapsed'
    $ctrl['CancelActivityBtn'].IsEnabled = $false

    $output = $null
    $errText = $null
    try {
        $output = $job.PowerShell.EndInvoke($job.Handle)
        if ($job.PowerShell.HadErrors -and $job.PowerShell.Streams.Error.Count -gt 0) {
            $errText = ($job.PowerShell.Streams.Error | ForEach-Object { $_.ToString() }) -join '; '
        }
    } catch {
        $errText = $_.Exception.Message
    } finally {
        try { $job.PowerShell.Dispose() } catch { <# Best-effort background cleanup #> }
        try { $job.Runspace.Close(); $job.Runspace.Dispose() } catch { <# Best-effort runspace cleanup #> }
    }

    if ($job.Cancelled) {
        $ctrl['ActivityStatusText'].Text = "Cancelled: $($job.Label)"
        Set-HeaderStatus 'Cancelled' '#F59E0B'
        Write-TechnicalLog "Operation cancelled: $($job.Label)" 'WARN'
        return
    }

    if ($errText) {
        $ctrl['ActivityStatusText'].Text = "Failed: $($job.Label)"
        Set-HeaderStatus 'Attention' '#EF4444'
        Write-TechnicalLog "$($job.Label) failed: $errText" 'ERROR'
        Set-LogDrawerVisible -Show $true
        return
    }

    $ctrl['ActivityStatusText'].Text = "Completed: $($job.Label)"
    Set-HeaderStatus 'Ready' '#22C55E'
    Write-TechnicalLog "Completed: $($job.Label)" 'INFO'
    if ($job.OnComplete) { & $job.OnComplete $output }
})

function Start-WuuBackgroundTask {
    param(
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$ScriptText,
        [Parameter(Mandatory = $false)][hashtable]$Variables = @{},
        [Parameter(Mandatory = $false)][scriptblock]$OnComplete = $null
    )

    if ($script:activeJob) {
        Write-TechnicalLog "Another background operation is already running ($($script:activeJob.Label))." 'WARN'
        return
    }

    $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('BackendPath', $backendPath)
    $rs.SessionStateProxy.SetVariable('RepoRoot', $repoRoot)
    foreach ($k in $Variables.Keys) {
        $rs.SessionStateProxy.SetVariable([string]$k, $Variables[$k])
    }

    $ps = [PowerShell]::Create()
    $ps.Runspace = $rs
    $preamble = ". `$BackendPath`n`$null = Initialize-WuuGuiBackend -RepoRoot `$RepoRoot`n"
    $null = $ps.AddScript($preamble + $ScriptText)
    $handle = $ps.BeginInvoke()

    $script:activeJob = [pscustomobject]@{
        Label      = $Label
        Runspace   = $rs
        PowerShell = $ps
        Handle     = $handle
        OnComplete = $OnComplete
        Cancelled  = $false
    }

    $ctrl['ActivityProgress'].Visibility = 'Visible'
    $ctrl['ActivityStatusText'].Text = "Running: $Label..."
    $ctrl['CancelActivityBtn'].IsEnabled = $true
    Set-HeaderStatus 'Working' '#38BDF8'
    Write-TechnicalLog "Started: $Label" 'INFO'
    $script:pollTimer.Start()
}

# --- Event Wiring ------------------------------------------------------------
$ctrl['ToggleLogBtn'].Add_Click({ Set-LogDrawerVisible -Show (-not $script:logExpanded) })
$ctrl['ClearLogBtn'].Add_Click({ $ctrl['TechnicalLogBox'].Clear() })
$ctrl['CancelActivityBtn'].Add_Click({
    if ($script:activeJob) {
        $script:activeJob.Cancelled = $true
        try { $script:activeJob.PowerShell.BeginStop($null, $null) } catch { <# Best-effort async stop #> }
        $ctrl['ActivityStatusText'].Text = "Cancelling: $($script:activeJob.Label)..."
    }
})

# Step Rail & Footer Navigation
$ctrl['RailStep1Btn'].Add_Click({ $script:currentStep = 1; Update-WorkflowView })
$ctrl['RailStep2Btn'].Add_Click({ $script:currentStep = 2; Update-WorkflowView })
$ctrl['RailStep3Btn'].Add_Click({ $script:currentStep = 3; Update-WorkflowView })
$ctrl['RailStep4Btn'].Add_Click({ $script:currentStep = 4; Update-WorkflowView })
$ctrl['PrevStepBtn'].Add_Click({ if ($script:currentStep -gt 1) { $script:currentStep--; Update-WorkflowView } })
$ctrl['NextStepBtn'].Add_Click({ if ($script:currentStep -lt 4) { $script:currentStep++; Update-WorkflowView } })

# Step 1: Add & Import Fleet
$ctrl['AddManualComputersBtn'].Add_Click({
    $existing = @($script:fleetRows | ForEach-Object { $_.Computer })
    $parsed = ConvertFrom-WuuComputerInput -InputText $ctrl['ManualComputersInput'].Text -ExistingComputers $existing
    $phase = [string]$ctrl['ManualPhaseCombo'].SelectedItem.Content
    foreach ($name in $parsed.Computers) {
        $script:fleetRows.Add([pscustomobject]@{
            Computer = $name; Phase = $phase; State = 'Queued'; Reachable = '-'; ServiceStatus = '-'; Status = 'Added (not probed yet)'
        })
    }
    $ctrl['ManualComputersInput'].Clear()
    Write-TechnicalLog "Added $($parsed.Computers.Count) host(s) ($($parsed.DuplicateCount) duplicate(s) skipped)." 'INFO'
    Update-FleetCounters
})

$importFileHandler = {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'CSV/TXT Files (*.csv;*.txt)|*.csv;*.txt|All Files (*.*)|*.*'
    $dlg.Title = 'Import Computer List'
    if ($dlg.ShowDialog()) {
        $existing = @($script:fleetRows | ForEach-Object { $_.Computer })
        $res = Import-WuuComputerListFile -Path $dlg.FileName -ExistingComputers $existing
        if ($res.Success) {
            foreach ($name in $res.Computers) {
                $script:fleetRows.Add([pscustomobject]@{
                    Computer = $name; Phase = 'Phase 1'; State = 'Queued'; Reachable = '-'; ServiceStatus = '-'; Status = 'Imported from file'
                })
            }
            Write-TechnicalLog "Imported $($res.Computers.Count) host(s) from $($dlg.FileName) ($($res.DuplicateCount) duplicate(s) skipped)." 'INFO'
            Update-FleetCounters
        } else {
            Write-TechnicalLog "File import failed: $($res.Error)" 'ERROR'
            Set-LogDrawerVisible -Show $true
        }
    }
}
$ctrl['ImportFileBtn'].Add_Click($importFileHandler)
$ctrl['FleetImportBtn'].Add_Click($importFileHandler)

$importAdHandler = {
    Start-WuuBackgroundTask -Label 'Import Active Directory Computers' `
        -ScriptText 'Get-WuuGuiAdComputers -MaxResults 500' `
        -OnComplete {
            param($res)
            $data = @($res)[0]
            if ($data -and $data.Success) {
                $existing = @($script:fleetRows | ForEach-Object { $_.Computer })
                $parsed = ConvertFrom-WuuComputerInput -InputText ($data.Computers -join ',') -ExistingComputers $existing
                foreach ($name in $parsed.Computers) {
                    $script:fleetRows.Add([pscustomobject]@{
                        Computer = $name; Phase = 'Phase 1'; State = 'Queued'; Reachable = '-'; ServiceStatus = '-'; Status = 'Imported from Active Directory'
                    })
                }
                Write-TechnicalLog "Imported $($parsed.Computers.Count) host(s) from Active Directory ($($parsed.DuplicateCount) duplicate(s) skipped)." 'INFO'
                Update-FleetCounters
            } else {
                $err = if ($data -and $data.Error) { $data.Error } else { 'Active Directory unavailable on this workstation.' }
                Write-TechnicalLog "Active Directory import failed: $err" 'WARN'
                Set-LogDrawerVisible -Show $true
            }
        }
}
$ctrl['ImportAdBtn'].Add_Click($importAdHandler)
$ctrl['FleetImportAdBtn'].Add_Click($importAdHandler)

$ctrl['SaveEncryptedBtn'].Add_Click({
    if ($script:fleetRows.Count -eq 0) { Write-TechnicalLog 'No computers to save.' 'WARN'; return }
    $pw = Show-PasswordPrompt -Title 'Encrypt Computer List' -Message 'Enter a passphrase to encrypt ComputerList.config:'
    if ($null -eq $pw) { return }
    $cfgPath = Join-Path $repoRoot 'ComputerList.config'
    $res = Save-ComputerListConfig -ComputerList @($script:fleetRows) -ConfigPath $cfgPath -Password $pw
    if ($res.Success) { Write-TechnicalLog "Saved encrypted config to $cfgPath" 'INFO' }
    else { Write-TechnicalLog "Save failed: $($res.Error)" 'ERROR'; Set-LogDrawerVisible -Show $true }
})

$ctrl['LoadEncryptedBtn'].Add_Click({
    $pw = Show-PasswordPrompt -Title 'Decrypt Computer List' -Message 'Enter the passphrase to decrypt ComputerList.config:'
    if ($null -eq $pw) { return }
    $cfgPath = Join-Path $repoRoot 'ComputerList.config'
    $res = Import-ComputerListConfig -ConfigPath $cfgPath -Password $pw
    if ($res.Success) {
        $script:fleetRows.Clear()
        foreach ($c in @($res.Config.Computers)) {
            $script:fleetRows.Add([pscustomobject]@{
                Computer = [string]$c.Computer; Phase = [string]$c.Phase; State = 'Queued'; Reachable = '-'; ServiceStatus = '-'; Status = 'Loaded from encrypted config'
            })
        }
        Write-TechnicalLog "Loaded $($script:fleetRows.Count) host(s) from $cfgPath" 'INFO'
        Update-FleetCounters
    } else {
        Write-TechnicalLog "Load failed: $($res.Error)" 'ERROR'
        Set-LogDrawerVisible -Show $true
    }
})

# Step 2: Credentials
$ctrl['UseCustomCredCheck'].Add_Click({
    $on = [bool]$ctrl['UseCustomCredCheck'].IsChecked
    $ctrl['CredUsernameBox'].IsEnabled = $on
    $ctrl['CredPasswordBox'].IsEnabled = $on
})
$ctrl['ApplyCredBtn'].Add_Click({
    if ($ctrl['UseCustomCredCheck'].IsChecked) {
        $u = $ctrl['CredUsernameBox'].Text.Trim()
        if (-not $u -or $ctrl['CredPasswordBox'].SecurePassword.Length -eq 0) {
            Write-TechnicalLog 'Enter both Domain\User and Password for alternate credentials.' 'WARN'
            Set-LogDrawerVisible -Show $true
            return
        }
        $global:CustomCredentials = New-Object System.Management.Automation.PSCredential($u, $ctrl['CredPasswordBox'].SecurePassword.Copy())
        $global:UseCustomCredentials = $true
        $ctrl['RailCredSummaryText'].Text = "Identity: $u"
        Write-TechnicalLog "Alternate credentials applied for '$u' (SecureString)." 'INFO'
    } else {
        $global:UseCustomCredentials = $false
        $global:CustomCredentials = $null
        $ctrl['RailCredSummaryText'].Text = 'Identity: Current Process'
        Write-TechnicalLog 'Using current elevated process identity.' 'INFO'
    }
    $script:stepDone[2] = $true
    Update-WorkflowView
})
$ctrl['ClearCredBtn'].Add_Click({
    $ctrl['UseCustomCredCheck'].IsChecked = $false
    $ctrl['CredUsernameBox'].Clear(); $ctrl['CredUsernameBox'].IsEnabled = $false
    $ctrl['CredPasswordBox'].Clear(); $ctrl['CredPasswordBox'].IsEnabled = $false
    $global:UseCustomCredentials = $false
    $global:CustomCredentials = $null
    $ctrl['RailCredSummaryText'].Text = 'Identity: Current Process'
    Write-TechnicalLog 'Reset to current process identity.' 'INFO'
})

# Probe Fleet (Background Runspace)
$probeFleetHandler = {
    if ($script:fleetRows.Count -eq 0) {
        Write-TechnicalLog 'Fleet is empty. Add at least one computer (e.g. localhost) first.' 'WARN'
        Set-LogDrawerVisible -Show $true
        return
    }
    $snapshot = @($script:fleetRows | ForEach-Object { [pscustomobject]@{ Computer = $_.Computer; Phase = $_.Phase } })
    $cred = if ($global:UseCustomCredentials) { $global:CustomCredentials } else { $null }
    Start-WuuBackgroundTask -Label "Fleet DCOM/WMI Probe ($($snapshot.Count) host(s))" `
        -Variables @{ TargetFleet = $snapshot; TargetCred = $cred } `
        -ScriptText 'Invoke-WuuGuiFleetProbe -Computers $TargetFleet -Credential $TargetCred -TimeoutSeconds 10' `
        -OnComplete {
            param($res)
            $script:fleetRows.Clear()
            foreach ($item in @($res)) { $script:fleetRows.Add($item) }
            $script:stepDone[3] = $true
            Update-FleetCounters
        }
}
$ctrl['QuickCheckBtn'].Add_Click($probeFleetHandler)
$ctrl['StepCheckUpdatesBtn'].Add_Click($probeFleetHandler)
$ctrl['FleetCheckBtn'].Add_Click($probeFleetHandler)

$ctrl['StepAuditWsusBtn'].Add_Click({
    $targetHost = if ($script:fleetRows.Count -gt 0) { [string]$script:fleetRows[0].Computer } else { $env:COMPUTERNAME }
    Start-WuuBackgroundTask -Label "WSUS Audit ($targetHost)" `
        -Variables @{ AuditTarget = $targetHost } `
        -ScriptText 'Invoke-WuuGuiWsusAudit -ComputerName $AuditTarget -RepoRoot $RepoRoot -TimeoutSeconds 60' `
        -OnComplete {
            param($res)
            $reportText = (@($res) -join [Environment]::NewLine)
            $ctrl['DiagOutputBox'].Text = $reportText
            Write-TechnicalLog "WSUS audit finished for $targetHost (view full output in Diagnostics tab)." 'INFO'
            Set-LogDrawerVisible -Show $true
        }
})

$runPatchAction = {
    param([string]$PatchAction)
    if ($script:fleetRows.Count -eq 0) {
        Write-TechnicalLog "Fleet is empty. Add at least one computer before running $PatchAction." 'WARN'
        Set-LogDrawerVisible -Show $true
        return
    }
    $snapshot = @($script:fleetRows | ForEach-Object { [pscustomobject]@{ Computer = $_.Computer; Phase = $_.Phase } })
    $cred = if ($global:UseCustomCredentials) { $global:CustomCredentials } else { $null }
    Start-WuuBackgroundTask -Label "$PatchAction Updates ($($snapshot.Count) host(s))" `
        -Variables @{ TargetFleet = $snapshot; TargetCred = $cred; PatchOp = $PatchAction } `
        -ScriptText 'Invoke-WuuGuiRemotePatchAction -Computers $TargetFleet -Action $PatchOp -Credential $TargetCred -RepoRoot $RepoRoot -TimeoutMinutes 60' `
        -OnComplete {
            param($res)
            $script:fleetRows.Clear()
            foreach ($item in @($res)) { $script:fleetRows.Add($item) }
            $script:stepDone[3] = $true
            Update-FleetCounters
        }
}
$ctrl['StepDownloadUpdatesBtn'].Add_Click({ & $runPatchAction 'Download' })
$ctrl['FleetDownloadBtn'].Add_Click({ & $runPatchAction 'Download' })
$ctrl['StepInstallUpdatesBtn'].Add_Click({ & $runPatchAction 'Install' })
$ctrl['FleetInstallBtn'].Add_Click({ & $runPatchAction 'Install' })

$ctrl['FleetRemoveSelectedBtn'].Add_Click({
    foreach ($sel in @($ctrl['FleetGrid'].SelectedItems)) { [void]$script:fleetRows.Remove($sel) }
    Update-FleetCounters
})

# Recovery Gate & Clear List
$ctrl['DangerConfirmCheck'].Add_Click({
    $ctrl['KillStuckBtn'].IsEnabled = [bool]$ctrl['DangerConfirmCheck'].IsChecked
})
$ctrl['ClearFleetBtn'].Add_Click({
    $script:fleetRows.Clear()
    Write-TechnicalLog 'Cleared in-memory host list.' 'INFO'
    Update-FleetCounters
})
$ctrl['KillStuckBtn'].Add_Click({
    $killer = Join-Path $repoRoot 'Kill-WUU-Processes.ps1'
    if (Test-Path -LiteralPath $killer) {
        Start-WuuBackgroundTask -Label 'Stop Stuck WUU Processes' -Variables @{ KillerPath = $killer } -ScriptText '& $KillerPath'
    }
})

# Compliance & Audit Tab
$refreshAuditHandler = {
    Start-WuuBackgroundTask -Label 'Audit Trail Scan & Hash Verification' `
        -ScriptText 'Get-WuuGuiAuditSummary -Period "all"' `
        -OnComplete {
            param($res)
            $data = @($res)[0]
            if ($data -and $data.Summary) {
                $ctrl['StatTotalRuns'].Text = [string]$data.Summary.TotalRuns
                $ctrl['StatSucceededRuns'].Text = [string]$data.Summary.SuccessfulRuns
                $ctrl['StatFailedRuns'].Text = [string]$data.Summary.FailedRuns
                $ctrl['StatRefusedRuns'].Text = [string]$data.Summary.DeniedRuns
                $chainMsg = if ($data.LatestLog) {
                    if ($data.ChainOk) { "Hash chain VALID ($($data.ChainChecked) record(s) in $($data.LatestLog))." }
                    else { "Hash chain FAILED: $($data.ChainProblem)" }
                } else { "No audit JSONL files found yet in $($data.AuditDir)." }
                $ctrl['AuditSummaryDetailText'].Text = $chainMsg
                $script:stepDone[4] = $true
                Update-WorkflowView
            }
        }
}
$ctrl['AuditRefreshBtn'].Add_Click($refreshAuditHandler)
$ctrl['AuditVerifyChainBtn'].Add_Click($refreshAuditHandler)
$ctrl['StepVerifyAuditBtn'].Add_Click($refreshAuditHandler)

$exportReportByFormat = {
    param([string]$DefaultFormat = 'Csv')
    $dlg = New-Object Microsoft.Win32.SaveFileDialog
    $dlg.Title = 'Export Compliance Report'
    $dlg.Filter = 'CSV Report (*.csv)|*.csv|JSON Report (*.json)|*.json|Markdown Report (*.md)|*.md'
    $extMap = @{ Csv = '.csv'; Json = '.json'; Markdown = '.md' }
    $dlg.FileName = "WUU2_Compliance_Report_$(Get-Date -Format 'yyyyMMdd_HHmmss')$($extMap[$DefaultFormat])"
    if ($dlg.ShowDialog()) {
        $ext = [System.IO.Path]::GetExtension($dlg.FileName).ToLowerInvariant()
        $fmt = switch ($ext) { '.json' { 'Json' } '.md' { 'Markdown' } default { 'Csv' } }
        Start-WuuBackgroundTask -Label "Export $fmt Compliance Report" `
            -Variables @{ OutPath = $dlg.FileName; OutFmt = $fmt } `
            -ScriptText 'Export-WuuGuiComplianceReport -Path $OutPath -Format $OutFmt' `
            -OnComplete {
                $script:stepDone[4] = $true
                Update-WorkflowView
            }
    }
}
$ctrl['AuditExportReportBtn'].Add_Click({ & $exportReportByFormat 'Csv' })
$ctrl['StepExportCsvBtn'].Add_Click({ & $exportReportByFormat 'Csv' })
$ctrl['StepExportJsonBtn'].Add_Click({ & $exportReportByFormat 'Json' })
$ctrl['StepExportMdBtn'].Add_Click({ & $exportReportByFormat 'Markdown' })

# Diagnostics Tab & Header Refresh
$runDiag = {
    param([string]$Kind)
    Start-WuuBackgroundTask -Label "Diagnostics ($Kind)" `
        -Variables @{ DiagKind = $Kind } `
        -ScriptText 'Get-WuuGuiDiagnosticsReport -Kind $DiagKind -RepoRoot $RepoRoot' `
        -OnComplete {
            param($res)
            $ctrl['DiagOutputBox'].Text = (@($res) -join [Environment]::NewLine)
        }
}
$ctrl['DiagRunPoolBtn'].Add_Click({ & $runDiag 'Pool' })
$ctrl['DiagRunAdBtn'].Add_Click({ & $runDiag 'ActiveDirectory' })
$ctrl['DiagRunHealthBtn'].Add_Click({ & $runDiag 'HostHealth' })
$ctrl['RefreshHeaderBtn'].Add_Click({ & $runDiag 'HostHealth' })

# Startup Summary & Clean Shutdown
$hostSummary = Get-WuuGuiHostSummary -RepoRoot $repoRoot
$elevLabel = if ($hostSummary.Elevated) { 'Elevated' } else { 'Standard (Run as Admin for full remote ops)' }
$ctrl['HeaderSubtitleText'].Text = "WUU2 $($hostSummary.Version)  |  PowerShell $($hostSummary.PowerShell) ($($hostSummary.ApartmentState))  |  $elevLabel"
Write-TechnicalLog "Initialized WUU2 Modern GUI ($($backendInfo.Version)) from $repoRoot" 'INFO'
Update-WorkflowView

$window.Add_Closed({
    $script:pollTimer.Stop()
    if ($script:activeJob) {
        try { $script:activeJob.PowerShell.Stop(); $script:activeJob.PowerShell.Dispose() } catch { <# Best-effort window-close cleanup #> }
        try { $script:activeJob.Runspace.Close(); $script:activeJob.Runspace.Dispose() } catch { <# Best-effort runspace close #> }
    }
    try { Close-WuuWorkerPool -TimeoutSeconds 5 | Out-Null } catch { <# Best-effort pool shutdown #> }
})

[void]$window.ShowDialog()
