function Get-BrewHealth {
    <#
    .SYNOPSIS
        Runs the Brewbase health checks and returns one object per check.
    .DESCRIPTION
        Checks free disk space for a path and, optionally, an HTTP health endpoint (with retries).
        Status is OK, Warning or Critical.
    .PARAMETER MinFreePercent
        Minimum free disk percentage. Default: the value in the configuration file.
    .PARAMETER Path
        A path on the drive to check. Default: the temporary folder's drive.
    .PARAMETER Url
        An HTTP(S) endpoint that must answer 200, for example http://localhost:3000/healthz.
    .EXAMPLE
        Get-BrewHealth -Url http://localhost:3000/healthz | Format-Table
    #>
    [CmdletBinding()]
    [OutputType('BrewOps.Health')]
    param(
        [ValidateRange(1, 90)][int]$MinFreePercent,
        [string]$Path,
        [string]$Url
    )
    if (-not $PSBoundParameters.ContainsKey('MinFreePercent')) { $MinFreePercent = [int](Get-BrewConfig).MinFreePercent }
    $diskArgs = @{}
    if ($Path) { $diskArgs['Path'] = $Path }
    $disk = Get-BrewDiskInfo @diskArgs
    $status = if ($disk.FreePercent -ge $MinFreePercent) { 'OK' }
    elseif ($disk.FreePercent -ge ($MinFreePercent / 2)) { 'Warning' }
    else { 'Critical' }
    Write-BrewLog -Message 'Disk check' -Data @{ freePercent = $disk.FreePercent; min = $MinFreePercent; status = $status }
    [pscustomobject]@{
        PSTypeName = 'BrewOps.Health'
        Host       = [Environment]::MachineName
        Check      = 'DiskFree'
        Status     = $status
        Detail     = "$($disk.FreePercent)% free on $($disk.Root) (minimum $MinFreePercent%)"
    }
    if ($Url) {
        try {
            $response = Invoke-BrewRetry -ScriptBlock { Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 5 }
            $urlStatus = if ([int]$response.StatusCode -eq 200) { 'OK' } else { 'Critical' }
            $detail = "HTTP $([int]$response.StatusCode) from $Url"
        }
        catch {
            $urlStatus = 'Critical'
            $detail = "No answer from ${Url}: $($_.Exception.Message)"
        }
        Write-BrewLog -Message 'Endpoint check' -Data @{ url = $Url; status = $urlStatus }
        [pscustomobject]@{
            PSTypeName = 'BrewOps.Health'
            Host       = [Environment]::MachineName
            Check      = 'Endpoint'
            Status     = $urlStatus
            Detail     = $detail
        }
    }
}
