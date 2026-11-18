function New-BrewUser {
    <#
    .SYNOPSIS
        Onboards a Brewbase user into a JSON directory file. Idempotent; supports -WhatIf.
    .DESCRIPTION
        Stand-in for a real identity system. If the user already exists, nothing changes and Status is AlreadyExists.
        No passwords or tokens are stored.
    .PARAMETER UserName
        Lower-case name, 3 to 32 characters: letters, digits and dots, starting with a letter.
    .PARAMETER Role
        barista, manager or ops.
    .PARAMETER DirectoryPath
        The JSON file to update. Default: users.json in the report folder.
    .EXAMPLE
        New-BrewUser -UserName ana.silva -Role barista -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)][ValidatePattern('^[a-z][a-z0-9.]{2,31}$')][string]$UserName,
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)][ValidateSet('barista', 'manager', 'ops')][string]$Role,
        [string]$DirectoryPath
    )
    process {
        if (-not $DirectoryPath) { $DirectoryPath = Join-Path (Get-BrewConfig).ReportDir 'users.json' }
        $users = @()
        if (Test-Path -LiteralPath $DirectoryPath) {
            $raw = Get-Content -LiteralPath $DirectoryPath -Raw
            # Windows PowerShell 5.1 returns a JSON array as ONE object; piping it to ForEach-Object enumerates it.
            if ($raw.Trim()) { $users = @($raw | ConvertFrom-Json | ForEach-Object { $_ }) }
        }
        if ($users | Where-Object { $_.UserName -eq $UserName }) {
            Write-BrewLog -Message 'User already exists' -Data @{ user = $UserName }
            return [pscustomobject]@{ UserName = $UserName; Role = $Role; Status = 'AlreadyExists' }
        }
        if ($PSCmdlet.ShouldProcess($UserName, "Add user with role $Role")) {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $DirectoryPath) | Out-Null
            $users += [pscustomobject]@{ UserName = $UserName; Role = $Role; CreatedUtc = (Get-Date).ToUniversalTime().ToString('o') }
            ConvertTo-Json -InputObject @($users) -Depth 3 | Set-Content -LiteralPath $DirectoryPath -Encoding UTF8
            Write-BrewLog -Message 'User created' -Data @{ user = $UserName; role = $Role }
            return [pscustomobject]@{ UserName = $UserName; Role = $Role; Status = 'Created' }
        }
        [pscustomobject]@{ UserName = $UserName; Role = $Role; Status = 'WhatIf' }
    }
}
