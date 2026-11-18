<#
.SYNOPSIS
    Reports facts about the PowerShell host that runs it, as JSON.
.DESCRIPTION
    Runs unchanged on Windows PowerShell 5.1 and on PowerShell 7 (Windows, Linux, macOS).
    It reads only; it changes nothing except the optional output file.
.PARAMETER OutFile
    Path of the JSON file to write. If omitted, the JSON goes to the pipeline.
#>
[CmdletBinding()]
param([string]$OutFile)

$psv = $PSVersionTable

# $IsWindows, $IsLinux and $IsMacOS exist only in PowerShell 6 and later.
if ($psv.PSEdition -eq 'Desktop') { $platform = 'Windows' }
elseif ($IsWindows) { $platform = 'Windows' }
elseif ($IsLinux)   { $platform = 'Linux' }
elseif ($IsMacOS)   { $platform = 'macOS' }
else                { $platform = 'Unknown' }

# Windows PowerShell 5.1 has no 'OS' key in $PSVersionTable.
if ($psv.ContainsKey('OS')) { $osText = $psv.OS } else { $osText = [Environment]::OSVersion.VersionString }

# What does Set-Content write for a non-ASCII character by default?
# U+00E9 is one byte (E9) in the Windows ANSI code page 1252 and two bytes (C3 A9) in UTF-8.
$tmp = [IO.Path]::GetTempFileName()
try {
    Set-Content -Path $tmp -Value ([string][char]0xE9)
    $firstByte = '{0:X2}' -f ([IO.File]::ReadAllBytes($tmp))[0]
}
finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }

$readLine = Get-Module -Name PSReadLine
$prediction = $null
if (Get-Command -Name Get-PSReadLineOption -ErrorAction SilentlyContinue) {
    $opt = Get-PSReadLineOption
    if ($opt.PSObject.Properties['PredictionSource']) { $prediction = [string]$opt.PredictionSource }
}

$profilePath = $PROFILE.CurrentUserCurrentHost
$report = [ordered]@{
    PSEdition           = [string]$psv.PSEdition
    PSVersion           = [string]$psv.PSVersion
    Platform            = $platform
    OS                  = [string]$osText
    DotNetRuntime       = [Runtime.InteropServices.RuntimeInformation]::FrameworkDescription
    HostName            = $Host.Name
    ProfilePath         = $profilePath
    ProfileExists       = [bool](Test-Path -LiteralPath $profilePath)
    ProfileMarker       = $env:C07_PROFILE_MARKER
    PSReadLineVersion   = if ($readLine) { [string]$readLine.Version } else { $null }
    PredictionSource    = $prediction
    DirectorySeparator  = [string][IO.Path]::DirectorySeparatorChar
    SetContentFirstByte = $firstByte
}

$json = [pscustomobject]$report | ConvertTo-Json
if ($OutFile) { Set-Content -Path $OutFile -Value $json -Encoding UTF8 } else { $json }
