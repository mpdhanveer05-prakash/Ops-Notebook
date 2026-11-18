function Invoke-BrewRetry {
    <#
    .SYNOPSIS
        Runs a script block, retrying with exponential back-off if it throws.
    .DESCRIPTION
        Use only for idempotent operations (reads, or writes that are safe to repeat). The last failure is rethrown.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][scriptblock]$ScriptBlock,
        [ValidateRange(1, 10)][int]$MaxAttempts = 3,
        [ValidateRange(0, 60000)][int]$DelayMs = 200
    )
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        try {
            return (& $ScriptBlock)
        }
        catch {
            Write-BrewLog -Level WARN -Message 'Attempt failed' -Data @{ attempt = $attempt; error = $_.Exception.Message }
            if ($attempt -eq $MaxAttempts) { throw }
            Start-Sleep -Milliseconds ($DelayMs * [math]::Pow(2, $attempt - 1))
        }
    }
}
