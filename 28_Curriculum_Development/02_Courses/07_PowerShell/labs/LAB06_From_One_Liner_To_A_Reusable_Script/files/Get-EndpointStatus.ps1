<#
.SYNOPSIS
Checks a list of HTTP endpoints and returns one status object per endpoint.

.DESCRIPTION
Reads a CSV with the columns name and url, requests each URL once and returns objects with
Name, Url, StatusCode, ElapsedMs and State (Healthy, Slow or Failed). The script returns objects,
never formatted text, so the caller decides how to display or filter the result.

.PARAMETER Path
Path to the CSV file. Required.

.PARAMETER TimeoutSec
Seconds to wait for each request before giving up. Default 5.

.PARAMETER SlowMs
A successful response slower than this many milliseconds is reported as Slow. Default 500.

.PARAMETER FailedOnly
Return only the endpoints whose State is Failed.

.EXAMPLE
.\Get-EndpointStatus.ps1 -Path .\endpoints.csv

Checks every endpoint in the file and returns the objects.

.EXAMPLE
.\Get-EndpointStatus.ps1 -Path .\endpoints.csv -SlowMs 2000 -FailedOnly | Format-Table

Shows only the failures, with a 2000 ms slow threshold.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Path,

    [int]$TimeoutSec = 5,

    [int]$SlowMs = 500,

    [switch]$FailedOnly
)

$rows = Import-Csv -LiteralPath $Path
Write-Verbose "Loaded $(@($rows).Count) endpoints from $Path"

foreach ($row in $rows) {
    Write-Verbose "Requesting $($row.url)"
    $status = $null
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $response = Invoke-WebRequest -Uri $row.url -UseBasicParsing -TimeoutSec $TimeoutSec -ErrorAction Stop
        $status = [int]$response.StatusCode
    }
    catch {
        # A 404 or 503 still produced an HTTP response; a refused connection did not.
        if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
    }
    $watch.Stop()

    $state = 'Failed'
    if ($status -ge 200 -and $status -lt 300) {
        $state = if ($watch.ElapsedMilliseconds -gt $SlowMs) { 'Slow' } else { 'Healthy' }
    }

    $result = [pscustomobject]@{
        PSTypeName = 'Brewbase.EndpointStatus'
        Name       = $row.name
        Url        = $row.url
        StatusCode = $status
        ElapsedMs  = [int]$watch.ElapsedMilliseconds
        State      = $state
    }
    if (-not $FailedOnly -or $state -eq 'Failed') { $result }
}
