#Requires -Version 5.1
<#
.DESCRIPTION
Active Directory connectivity diagnostics and LDAP helper functions for WUU2 (GUI Edition).
Extracted from Wuu.Core.psm1 to keep AD logic modular and headlessly testable.
#>

function Test-WuuActiveDirectoryConnectivity {
    <#
    .SYNOPSIS Runs non-throwing AD prerequisites and connectivity checks and returns diagnostic lines.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)][string]$WuuRoot = (Split-Path $PSScriptRoot -Parent)
    )

    $results = New-Object System.Collections.Generic.List[string]

    # Test 1: Domain join status
    try {
        $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($computerSystem.PartOfDomain) {
            $results.Add("[OK] Computer is domain-joined: $($computerSystem.Domain)")
        } else {
            $results.Add("[ERROR] Computer is NOT domain-joined (workgroup: $($computerSystem.Workgroup))")
            $results.Add("  This is likely why AD import is not working.")
        }
    } catch {
        $results.Add("[ERROR] Error checking domain membership: $($_.Exception.Message)")
    }

    # Test 2: Domain connectivity
    try {
        $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetCurrentDomain()
        $results.Add("[OK] Successfully connected to domain: $($domain.Name)")
    } catch {
        $results.Add("[ERROR] Error connecting to domain: $($_.Exception.Message)")
        $results.Add("  Error type: $($_.Exception.GetType().Name)")
    }

    # Test 3: LDAP OU search
    try {
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = '(objectCategory=organizationalUnit)'
        $searcher.SearchScope = 'OneLevel'
        $searchResults = $searcher.FindAll()
        $results.Add("[OK] LDAP search successful, found $($searchResults.Count) organizational units")
    } catch {
        $results.Add("[ERROR] LDAP search failed: $($_.Exception.Message)")
    }

    # Test 4: LDAP computer search
    try {
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = '(&(objectCategory=computer)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))'
        $searcher.PropertiesToLoad.Add('name') | Out-Null
        $searcher.SizeLimit = 5
        $searchResults = $searcher.FindAll()
        $results.Add("[OK] Computer search successful, found $($searchResults.Count) computers (limited to 5)")
        if ($searchResults.Count -gt 0) {
            $results.Add('  Sample computers found:')
            foreach ($sr in $searchResults) {
                $results.Add("    - $($sr.Properties.name[0])")
            }
        }
    } catch {
        $results.Add("[ERROR] Computer search failed: $($_.Exception.Message)")
    }

    # Test 5: OU selector XAML presence
    $ouPickerPath = Join-Path $WuuRoot 'ui\OUSelector.xaml'
    if (Test-Path -LiteralPath $ouPickerPath) {
        $results.Add("[OK] OUSelector.xaml found at: $ouPickerPath")
    } else {
        $results.Add("[ERROR] OUSelector.xaml NOT found at: $ouPickerPath")
    }

    return @($results.ToArray())
}

Export-ModuleMember -Function @('Test-WuuActiveDirectoryConnectivity')
