# The one-liner from the previous lesson: it works, but only for you, today, with this file name.
Import-Csv .\endpoints.csv | ForEach-Object { try { $r = Invoke-WebRequest $_.url -UseBasicParsing -TimeoutSec 5; "$($_.name) $($r.StatusCode)" } catch { "$($_.name) FAILED" } }
