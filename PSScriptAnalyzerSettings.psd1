@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Interactive CLI/validation scripts intentionally use Write-Host for operator output
        'PSAvoidUsingWriteHost'
        # WUU2 uses explicit $global:* startup configuration in Wuu.Configuration.psm1
        'PSAvoidGlobalVars'
        # Internal GUI/worker helpers do not expose -WhatIf/-Confirm
        'PSUseShouldProcessForStateChangingFunctions'
        # Established exported function names (e.g. Import-WuuModules, Get-RemoteCredentials) are public APIs
        'PSUseSingularNouns'
    )
}
