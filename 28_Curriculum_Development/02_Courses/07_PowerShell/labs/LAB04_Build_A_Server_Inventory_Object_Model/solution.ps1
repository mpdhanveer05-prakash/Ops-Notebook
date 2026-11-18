# C07-LAB04 reference solution: writes a complete inventory.ps1 into the working folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab04' }
$code = @'
# C07-LAB04 reference solution
function Import-ServerInventory {
    param([Parameter(Mandatory)][string]$Path)

    $roles = 'web', 'api', 'db', 'cache', 'queue', 'worker', 'build', 'monitor', 'edge'
    $valid = [System.Collections.Generic.List[object]]::new()
    $invalid = [System.Collections.Generic.List[object]]::new()
    $lineNumber = 0

    foreach ($line in Get-Content -LiteralPath $Path) {
        $lineNumber++
        $text = $line.Trim()
        if ($text -eq '' -or $text.StartsWith('#')) { continue }

        $fields = @($text -split '\|' | ForEach-Object { $_.Trim() })
        if ($fields.Count -ne 5) {
            $invalid.Add([pscustomobject]@{ LineNumber = $lineNumber; Name = $null; Line = $text; Reason = "fields: expected 5 fields separated by |, found $($fields.Count)" })
            continue
        }
        $name, $address, $versionText, $dateText, $role = $fields

        $problems = [System.Collections.Generic.List[string]]::new()

        $ip = $null
        $fullAddress = $address.Contains(':') -or ($address.Split('.').Count -eq 4)
        if (-not ($fullAddress -and [ipaddress]::TryParse($address, [ref]$ip))) {
            $problems.Add("address '$address' is not a full IPv4 or IPv6 address")
        }

        $version = $null
        if (-not [version]::TryParse($versionText, [ref]$version)) {
            $problems.Add("version '$versionText' is not major.minor[.build[.revision]]")
        }

        $date = [datetime]::MinValue
        $style = [System.Globalization.DateTimeStyles]::None
        if (-not [datetime]::TryParseExact($dateText, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, $style, [ref]$date)) {
            $problems.Add("commissioned '$dateText' is not a real date in yyyy-MM-dd")
        }

        if ($role -notin $roles) { $problems.Add("role '$role' is not one of the allowed roles") }

        if ($problems.Count -gt 0) {
            $invalid.Add([pscustomobject]@{ LineNumber = $lineNumber; Name = $name; Line = $text; Reason = ($problems -join '; ') })
            continue
        }
        $valid.Add([pscustomobject]@{
            Name         = [string]$name
            Address      = [ipaddress]$ip
            Version      = [version]$version
            Commissioned = [datetime]$date
            Role         = [string]$role
        })
    }

    $sorted = @($valid | Sort-Object -Property Commissioned, Name)
    $index = [ordered]@{}
    foreach ($server in $sorted) { $index[$server.Name] = $server }

    [pscustomobject]@{ Servers = $sorted; Invalid = @($invalid); Index = $index }
}
'@
Set-Content -Path (Join-Path $lab 'inventory.ps1') -Value $code -Encoding UTF8
Write-Host "Reference solution written to $(Join-Path $lab 'inventory.ps1')"
