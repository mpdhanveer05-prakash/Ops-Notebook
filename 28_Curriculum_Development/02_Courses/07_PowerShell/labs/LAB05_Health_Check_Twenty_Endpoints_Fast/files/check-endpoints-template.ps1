# C07-LAB05 check-endpoints.ps1 (starter). Health-check every URL in endpoints.csv and classify it.
#
#   .\check-endpoints.ps1 -Mode Sequential      # one URL after another (works in Windows PowerShell 5.1 and 7)
#   .\check-endpoints.ps1 -Mode Parallel        # ForEach-Object -Parallel (PowerShell 7 only)
#
# Classification rules, applied with a SWITCH statement on the status code and the elapsed milliseconds:
#   healthy : HTTP 200 answered in under 1000 ms
#   slow    : HTTP 200 answered in 1000 ms or more
#   failed  : any other status code (for example 503), or no answer at all (status code 0)
#
# Outputs, in the folder of this script ($PSScriptRoot):
#   results-<mode>.csv    Name, Url, StatusCode, ElapsedMs, Class   (20 rows, in the order of endpoints.csv)
#   summary-<mode>.json   Mode, Total, Healthy, Slow, Failed, TotalSeconds   (TotalSeconds = wall-clock time of the whole run)
#
# Hints: use System.Net.Http.HttpClient (Add-Type -AssemblyName System.Net.Http in Windows PowerShell 5.1) with a 5 second Timeout:
#   $status = [int]$client.GetAsync($url).Result.StatusCode   -- HTTP 503 is a normal response here, not an exception;
#   when nothing answers, .Result throws: catch it and use status code 0.
# (Invoke-WebRequest works too, but throws on HTTP errors, and some endpoint-protection products remove scripts
#  that call it from the temp folder: see the README troubleshooting table.)
# Time each request with [Diagnostics.Stopwatch]. In -Parallel mode variables from outside need $using:.
[CmdletBinding()]
param(
    [ValidateSet('Sequential', 'Parallel')][string]$Mode = 'Sequential',
    [string]$Path,
    [int]$ThrottleLimit = 10
)
$ErrorActionPreference = 'Stop'
# $PSScriptRoot is empty inside a param() default in Windows PowerShell 5.1, so set the default here
if (-not $Path) { $Path = Join-Path $PSScriptRoot 'endpoints.csv' }

# TODO 1: read the CSV with Import-Csv
# TODO 2: write a script block (or function) that checks ONE row and returns [pscustomobject] Name, Url, StatusCode, ElapsedMs, Class
# TODO 3: classify with switch (the status code first, then the elapsed time for 200)
# TODO 4: Sequential: foreach loop. Parallel: ForEach-Object -Parallel -ThrottleLimit $ThrottleLimit (stop with a clear message if the edition is not 7)
# TODO 5: measure the whole run with Measure-Command or a Stopwatch, write results-<mode>.csv and summary-<mode>.json
