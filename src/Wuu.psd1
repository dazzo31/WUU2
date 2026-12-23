@{
    RootModule           = 'Wuu.Core.psm1'
    ModuleVersion        = '1.7.0'
    GUID                 = '7a4c9f21-6e8b-4d3a-9c52-1f0e8b3d4a91'
    Author               = 'dazzo31'
    Copyright            = '(c) 2014 Boe Prox, 2016 Tyler Siegrist, 2018 HanSolo71, 2025-2026 dazzo31. MIT License.'
    Description          = 'Windows Update Utility (WUU2) - WPF GUI tool for checking, downloading, and installing Windows Updates on remote machines over DCOM/WMI.'
    PowerShellVersion    = '5.1'
    FunctionsToExport    = @('Import-WuuModules', 'Start-WuuApplication')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags       = @('WindowsUpdate', 'WSUS', 'PatchManagement', 'WPF', 'GUI', 'DCOM', 'WMI')
            LicenseUri = 'https://github.com/dazzo31/WUU2/blob/master/LICENSE'
            ProjectUri = 'https://github.com/dazzo31/WUU2'
        }
    }
}
