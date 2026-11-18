# C07-LAB04 check. Prints PASS/FAIL lines; exits 1 on any failure.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab04' }
$script:fail = 0
function Test-Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host "PASS $Name" } else { Write-Host "FAIL $Name $Detail"; $script:fail++ }
}
function Join-Text($x) { if ($null -eq $x) { '<null>' } else { (@($x) | ForEach-Object { "$_" }) -join ', ' } }

$file = Join-Path $lab 'inventory.ps1'
. $file
$inv = $null
try { $inv = Import-ServerInventory -Path (Join-Path $lab 'servers.txt') } catch { Write-Host "  (Import-ServerInventory threw: $($_.Exception.Message))" }
Test-Check 'Import-ServerInventory returns one object' ($null -ne $inv -and $inv.PSObject.Properties['Servers'] -and $inv.PSObject.Properties['Invalid'] -and $inv.PSObject.Properties['Index'])
if ($null -eq $inv -or -not $inv.PSObject.Properties['Servers']) {
    Write-Host 'FAIL nothing more can be checked until the function returns Servers, Invalid and Index'
    exit 1
}

$servers = @($inv.Servers)
$invalid = @($inv.Invalid)
Test-Check '7 valid servers' ($servers.Count -eq 7) "found $($servers.Count)"
Test-Check '6 invalid lines' ($invalid.Count -eq 6) "found $($invalid.Count)"

$typesOk = $servers.Count -gt 0
foreach ($s in $servers) {
    if ($s.Name -isnot [string] -or $s.Address -isnot [ipaddress] -or $s.Version -isnot [version] -or $s.Commissioned -isnot [datetime] -or $s.Role -isnot [string]) { $typesOk = $false }
}
Test-Check 'every server has typed properties (string, ipaddress, version, datetime, string)' $typesOk

$expectedOrder = 'db01', 'build01', 'api01', 'api02', 'web01', 'web02', 'monitor01'
$gotOrder = @($servers | ForEach-Object { $_.Name })
Test-Check 'servers sorted by Commissioned then Name' ((Join-Text $gotOrder) -eq (Join-Text $expectedOrder)) "got [$(Join-Text $gotOrder)]"

$idx = $inv.Index
Test-Check 'Index is an [ordered] dictionary in the same order' (($idx -is [System.Collections.Specialized.OrderedDictionary]) -and ((Join-Text @($idx.Keys)) -eq (Join-Text $expectedOrder))) "got $($idx.GetType().Name)"
Test-Check 'Index lookup returns the typed object' (($null -ne $idx['db01']) -and ($idx['db01'].Version.Major -eq 5) -and ($idx['monitor01'].Address.AddressFamily -eq 'InterNetworkV6'))

$old = @($servers | Where-Object { $_.Version -lt [version]'7.6' }).Count
Test-Check 'three servers run a version older than 7.6 (api01, api02, db01)' ($old -eq 3) "found $old"

$names = @($invalid | ForEach-Object { $_.Name } | Where-Object { $_ } | Sort-Object)
Test-Check 'invalid lines name cache01, edge01, queue01, rogue01, worker01' ((Join-Text $names) -eq 'cache01, edge01, queue01, rogue01, worker01') "got [$(Join-Text $names)]"
Test-Check 'the line without separators is invalid with reason "fields"' (@($invalid | Where-Object { $null -eq $_.Name -and $_.Reason -match 'fields' }).Count -eq 1)
function Reason($n) { @($invalid | Where-Object Name -eq $n | ForEach-Object { $_.Reason }) -join ' ' }
Test-Check 'cache01: address problem' ((Reason 'cache01') -match 'address')
Test-Check 'edge01: short address 10.1 rejected' ((Reason 'edge01') -match 'address')
Test-Check 'queue01: version AND commissioned problems both reported' (((Reason 'queue01') -match 'version') -and ((Reason 'queue01') -match 'commissioned'))
Test-Check 'worker01: commissioned problem' ((Reason 'worker01') -match 'commissioned')
Test-Check 'rogue01: role problem' ((Reason 'rogue01') -match 'role')
Test-Check 'Invalid items have a LineNumber [int]' (@($invalid | Where-Object { $_.LineNumber -isnot [int] -or $_.LineNumber -lt 1 }).Count -eq 0)

$src = Get-Content -Raw $file
Test-Check 'source uses [pscustomobject] and [ordered]' (($src -match '\[pscustomobject\]') -and ($src -match '\[ordered\]'))
$plus = Select-String -InputObject $src -Pattern '(?m)^[^#\r\n]*\+=' -AllMatches
Test-Check 'source does not use += to grow an array' (-not $plus) 'collect into a List or assign the output of a foreach'

if ($script:fail -gt 0) { Write-Host "$($script:fail) check(s) failed"; exit 1 }
Write-Host 'All checks passed'
