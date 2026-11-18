function Write-BrewLog {
    <#
    .SYNOPSIS
        Writes one structured JSON log line with the module's correlation ID.
    .DESCRIPTION
        If the environment variable BREWOPS_LOG names a file, the line is appended there. Otherwise it goes to the
        verbose stream. Never pass secrets in -Data.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level = 'INFO',
        [Parameter(Mandatory)][string]$Message,
        [hashtable]$Data = @{}
    )
    $entry = [ordered]@{
        ts            = (Get-Date).ToUniversalTime().ToString('o')
        level         = $Level
        correlationId = $script:CorrelationId
        message       = $Message
        data          = $Data
    }
    $line = $entry | ConvertTo-Json -Compress -Depth 4
    if ($env:BREWOPS_LOG) {
        [IO.File]::AppendAllText($env:BREWOPS_LOG, $line + [Environment]::NewLine)
    }
    else {
        Write-Verbose $line
    }
}
