# BrewbaseTools.ps1 - reference solution for C07-LAB07. Dot-source it:  . .\BrewbaseTools.ps1

# Service name -> base URL. The defaults match the Brewbase Compose file; the lab overrides them (see lab-config.ps1).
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
    if (-not $script:BrewbaseServiceMap.ContainsKey($Name)) {
        throw "Unknown Brewbase service '$Name'. Known: $($script:BrewbaseServiceMap.Keys -join ', ')"
    }
    $script:BrewbaseServiceMap[$Name].TrimEnd('/')
}

function Test-BrewbaseHealth {
    <#
    .SYNOPSIS
    Checks the liveness (/healthz) and readiness (/readyz) endpoints of Brewbase services.
    .DESCRIPTION
    Accepts service names or base URLs, from the pipeline or by parameter, and returns one result
    object per service with Healthy = $true only when both endpoints answer 200.
    .PARAMETER Name
    One or more known service names (for example orders-api). Pipeline input is accepted.
    .PARAMETER Url
    One or more base URLs, for example http://localhost:3000. Pipeline input by property name (alias Uri).
    .PARAMETER TimeoutSec
    Seconds to wait for each request, 1 to 30. Default 5.
    .EXAMPLE
    Test-BrewbaseHealth -Name orders-api
    .EXAMPLE
    'orders-api', 'payments' | Test-BrewbaseHealth | Where-Object { -not $_.Healthy }
    .EXAMPLE
    Test-BrewbaseHealth -Url http://localhost:3000 -Verbose
    #>
    [CmdletBinding(DefaultParameterSetName = 'ByName')]
    [OutputType('Brewbase.HealthResult')]
    param(
        [Parameter(ParameterSetName = 'ByName', Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Name,

        [Parameter(ParameterSetName = 'ByUrl', Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Uri')]
        [ValidatePattern('^https?://')]
        [string[]]$Url,

        [ValidateRange(1, 30)]
        [int]$TimeoutSec = 5
    )

    begin {
        Write-Verbose "Parameter set: $($PSCmdlet.ParameterSetName)"
        function Get-StatusCode([string]$Uri, [int]$Timeout) {
            try {
                [int](Invoke-WebRequest -Uri $Uri -UseBasicParsing -TimeoutSec $Timeout -ErrorAction Stop).StatusCode
            }
            catch {
                if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { $null }
            }
        }
    }

    process {
        $targets = if ($PSCmdlet.ParameterSetName -eq 'ByName') {
            foreach ($n in $Name) { [pscustomobject]@{ Service = $n; Base = Get-BrewbaseBaseUrl -Name $n } }
        }
        else {
            foreach ($u in $Url) { [pscustomobject]@{ Service = $u; Base = $u.TrimEnd('/') } }
        }

        foreach ($t in $targets) {
            Write-Verbose "Checking $($t.Service) at $($t.Base)"
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $live = Get-StatusCode "$($t.Base)/healthz" $TimeoutSec
            $ready = Get-StatusCode "$($t.Base)/readyz" $TimeoutSec
            $watch.Stop()
            [pscustomobject]@{
                PSTypeName = 'Brewbase.HealthResult'
                Service    = $t.Service
                Url        = $t.Base
                LiveCode   = $live
                ReadyCode  = $ready
                Healthy    = ($live -eq 200 -and $ready -eq 200)
                ElapsedMs  = [int]$watch.ElapsedMilliseconds
            }
        }
    }
}

function Restart-BrewbaseService {
    <#
    .SYNOPSIS
    Restarts a Brewbase service by calling its admin restart endpoint.
    .DESCRIPTION
    Supports -WhatIf and -Confirm. In the lab, the restart is an HTTP POST to the mock service;
    on a real Compose host you would run docker compose restart instead.
    .PARAMETER Name
    The service name to restart.
    .EXAMPLE
    Restart-BrewbaseService -Name orders-api -WhatIf
    .EXAMPLE
    Restart-BrewbaseService -Name orders-api -Confirm:$false
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('Brewbase.RestartResult')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )
    process {
        $base = Get-BrewbaseBaseUrl -Name $Name
        if ($PSCmdlet.ShouldProcess($Name, 'Restart Brewbase service')) {
            Write-Verbose "POST $base/admin/restart"
            $r = Invoke-WebRequest -Uri "$base/admin/restart" -Method Post -UseBasicParsing -ErrorAction Stop
            [pscustomobject]@{ PSTypeName = 'Brewbase.RestartResult'; Service = $Name; StatusCode = [int]$r.StatusCode; Restarted = $true }
        }
    }
}

# Register tab completion for -Name on both functions.
$completer = { param($cmd, $param, $word) $script:BrewbaseServiceMap.Keys | Where-Object { $_ -like "$word*" } | Sort-Object | ForEach-Object { [System.Management.Automation.CompletionResult]::new($_) } }
Register-ArgumentCompleter -CommandName Test-BrewbaseHealth, Restart-BrewbaseService -ParameterName Name -ScriptBlock $completer
