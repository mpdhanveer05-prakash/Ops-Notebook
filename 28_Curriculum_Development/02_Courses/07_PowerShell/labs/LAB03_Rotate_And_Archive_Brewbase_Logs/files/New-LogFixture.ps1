# C07-LAB03 fixture generator. Dot-source it, then call New-LogFixture -Path <folder>.
# Creates 24 JSON-lines log files (2 services x 12 days) plus one unrelated old README.txt.
# Ages are chosen so the 7-day cutoff is never ambiguous: a file for day N is (N days minus 1 hour) old,
# so days 1 to 7 are newer than 7 days (14 files) and days 8 to 12 are older (10 files, 5 archives).
function New-LogFixture {
    param([Parameter(Mandatory)][string]$Path)
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
    $now = Get-Date
    foreach ($day in 1..12) {
        $stamp = $now.AddDays(-$day)
        foreach ($svc in 'orders-api', 'inventory-api') {
            $name = '{0}-{1}.json' -f $svc, $stamp.ToString('yyyy-MM-dd')
            $lines = foreach ($i in 1..200) {
                '{{"ts":"{0}","level":"INFO","svc":"{1}","msg":"request handled","requestId":{2},"ms":{3}}}' -f $stamp.ToString('yyyy-MM-ddT00:00:00'), $svc, (1000 + $i), (20 + ($i % 37))
            }
            $file = Join-Path $Path $name
            [IO.File]::WriteAllLines($file, [string[]]$lines)
            (Get-Item -LiteralPath $file).LastWriteTime = $stamp.AddHours(1)
        }
    }
    $readme = Join-Path $Path 'README.txt'
    Set-Content -Path $readme -Value 'Brewbase log folder. Do not rotate this file.'
    (Get-Item -LiteralPath $readme).LastWriteTime = $now.AddDays(-30)
}
