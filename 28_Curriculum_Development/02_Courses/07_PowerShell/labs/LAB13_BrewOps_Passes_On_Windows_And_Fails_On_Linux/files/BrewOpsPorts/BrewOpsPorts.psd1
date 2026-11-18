@{
    RootModule        = 'BrewOpsPorts.psm1'
    ModuleVersion     = '0.2.0'
    GUID              = '5f0c3a52-2d0b-4b77-9a55-0c9a7f6f1c01'
    Author            = 'Brewbase Ops'
    Description       = 'Brewbase log and host helpers (lab version, contains portability faults)'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Get-BrewLogFiles', 'Get-BrewLogErrorCount', 'Get-BrewHostInfo', 'Get-BrewConfigPath', 'Get-BrewFileLabel', 'Get-BrewDefault')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
