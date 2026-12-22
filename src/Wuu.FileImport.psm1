#Requires -Version 5.1
<#
.DESCRIPTION
CSV and plain-text computer-list file import helpers for WUU2 (GUI Edition).
Extracted from Wuu.Core.psm1 to keep file parsing and deduplication headlessly testable.
#>

function Import-WuuComputerListFile {
    <#
    .SYNOPSIS Reads computer names from a CSV or TXT file with column auto-detection and deduplication.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory = $false)][string[]]$ExistingComputers = @(),
        [Parameter(Mandatory = $false)][string]$ColumnName = ''
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return @{ Success = $false; Computers = @(); DuplicateCount = 0; Error = "File not found: $Path"; NeedsColumnSelection = $false; Columns = @() }
    }

    try {
        $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
        $rawNames = New-Object System.Collections.Generic.List[string]

        if ($ext -eq '.csv') {
            $csvData = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)
            if ($csvData.Count -eq 0) {
                return @{ Success = $true; Computers = @(); DuplicateCount = 0; Error = $null; NeedsColumnSelection = $false; Columns = @() }
            }

            $columns = @($csvData[0].PSObject.Properties.Name)
            $selectedCol = $null
            if ($ColumnName -and ($columns -contains $ColumnName)) {
                $selectedCol = $ColumnName
            } else {
                foreach ($candidate in @('Computer', 'ComputerName', 'Name', 'Hostname', 'Host', 'Server', 'Machine')) {
                    if ($columns -contains $candidate) { $selectedCol = $candidate; break }
                }
            }

            if (-not $selectedCol) {
                return @{ Success = $false; Computers = @(); DuplicateCount = 0; Error = 'Could not auto-detect computer column'; NeedsColumnSelection = $true; Columns = $columns }
            }

            foreach ($row in $csvData) {
                $val = $row.$selectedCol
                if ($null -ne $val -and -not [string]::IsNullOrWhiteSpace([string]$val)) {
                    $rawNames.Add(([string]$val).Trim())
                }
            }
        } else {
            foreach ($line in @(Get-Content -LiteralPath $Path -ErrorAction Stop)) {
                if ($null -eq $line) { continue }
                $trimmed = $line.Trim()
                if ($trimmed -eq '' -or $trimmed.StartsWith('#')) { continue }
                foreach ($token in ($trimmed -split '[\s,;]+')) {
                    if (-not [string]::IsNullOrWhiteSpace($token)) {
                        $rawNames.Add($token.Trim())
                    }
                }
            }
        }

        $seen = @{}
        foreach ($e in @($ExistingComputers)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$e)) {
                $seen[([string]$e).Trim().ToLowerInvariant()] = $true
            }
        }

        $unique = New-Object System.Collections.Generic.List[string]
        $dups = 0
        foreach ($name in $rawNames) {
            $key = $name.ToLowerInvariant()
            if ($seen.ContainsKey($key)) {
                $dups++
            } else {
                $seen[$key] = $true
                $unique.Add($name)
            }
        }

        return @{
            Success              = $true
            Computers            = @($unique.ToArray())
            DuplicateCount       = $dups
            Error                = $null
            NeedsColumnSelection = $false
            Columns              = @()
        }
    } catch {
        return @{
            Success              = $false
            Computers            = @()
            DuplicateCount       = 0
            Error                = $_.Exception.Message
            NeedsColumnSelection = $false
            Columns              = @()
        }
    }
}

Export-ModuleMember -Function @('Import-WuuComputerListFile')
