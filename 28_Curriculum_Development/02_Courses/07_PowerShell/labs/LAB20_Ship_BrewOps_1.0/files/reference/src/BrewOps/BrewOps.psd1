@{
    RootModule            = 'BrewOps.psm1'
    ModuleVersion         = '1.0.0'
    GUID                  = '6f0c4f5e-3c2a-4c1e-9b1d-2a7e5d8c1b40'
    Author                = 'Brewbase Platform Team'
    CompanyName           = 'Brewbase'
    Copyright             = '(c) Brewbase. Training material.'
    Description           = 'Operations toolkit for the Brewbase reference application: health checks, reports, onboarding and cleanup.'
    PowerShellVersion     = '5.1'
    CompatiblePSEditions  = @('Desktop', 'Core')
    FunctionsToExport     = @('Get-BrewConfig', 'Get-BrewHealth', 'New-BrewReport', 'New-BrewUser', 'Remove-BrewTempData')
    CmdletsToExport       = @()
    VariablesToExport     = @()
    AliasesToExport       = @()
    PrivateData           = @{ PSData = @{ Tags = @('brewbase', 'operations', 'training') } }
}
