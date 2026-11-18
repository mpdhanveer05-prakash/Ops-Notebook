# BrewbaseTools.ps1 - starting point for C07-LAB07. Save your finished version as BrewbaseTools.ps1 in the lab folder.
# Dot-source it with:  . .\BrewbaseTools.ps1 ; . .\lab-config.ps1

if (-not $script:BrewbaseServiceMap) {
    $script:BrewbaseServiceMap = @{ 'orders-api' = 'http://localhost:3000' }
}

function Set-BrewbaseServiceUrl {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][ValidatePattern('^https?://')][string]$Url)
    $script:BrewbaseServiceMap[$Name] = $Url
}

function Get-BrewbaseBaseUrl {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    if (-not $script:BrewbaseServiceMap.ContainsKey($Name)) { throw "Unknown Brewbase service '$Name'." }
    $script:BrewbaseServiceMap[$Name].TrimEnd('/')
}

# TODO 1: Test-BrewbaseHealth
#   - advanced function, two parameter sets: ByName (default; -Name string[], mandatory, pipeline input)
#     and ByUrl (-Url string[], alias Uri, mandatory, pipeline input by property name, must start with http:// or https://)
#   - -TimeoutSec, 1 to 30, default 5
#   - begin/process: one result object per service with PSTypeName 'Brewbase.HealthResult' and the properties
#     Service, Url, LiveCode, ReadyCode, Healthy (both 200), ElapsedMs. LiveCode/ReadyCode are $null when nothing answers.
#   - [OutputType('Brewbase.HealthResult')], comment-based help with an example, Write-Verbose narration

# TODO 2: Restart-BrewbaseService
#   - SupportsShouldProcess, ConfirmImpact High, -Name mandatory (pipeline input)
#   - only when $PSCmdlet.ShouldProcess(...) says yes: POST "<base>/admin/restart" and return an object
#     with PSTypeName 'Brewbase.RestartResult' and the properties Service, StatusCode, Restarted
